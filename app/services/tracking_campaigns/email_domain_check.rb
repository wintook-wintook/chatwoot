# frozen_string_literal: true

require 'resolv'

# Campaña con Vendedor IA por correo — ¿el dominio de la bandeja está listo para mandar campañas? Gmail y Yahoo
# piden a quien manda correo masivo SPF o DKIM, y DMARC; sin eso el correo cae en spam o se rechaza.
#
#   SPF    TXT del dominio que empieza con «v=spf1»
#   DMARC  TXT de _dmarc.<dominio> que empieza con «v=DMARC1»
#   DKIM   TXT de <selector>._domainkey.<dominio> con «v=DKIM1» o «p=»; el selector lo pone cada proveedor, así que se
#          prueban los comunes (Google, Microsoft, los de los envíos más usados). No encontrarlo no es prueba de que falte.
#   free   gmail.com, hotmail.com…: un correo gratis no sirve para campañas (no se le pueden poner SPF ni DKIM propios)
#
# Si el DNS no contesta, el dato queda en nil («no se pudo revisar»), no en false. Las consultas van al mismo tiempo
# (una por hilo) con un tope de BUDGET segundos para todas: antes iban una tras otra (hasta 17 × 2 s) y la revisión de
# la campaña tronaba por tiempo. Cualquier otro error regresa error: true («No se pudo verificar el dominio»), nunca
# truena. Se recuerda una hora por dominio (solo si algo contestó).
#
#   TrackingCampaigns::EmailDomainCheck.call('ventas@empresa.com')
#   → { domain: 'empresa.com', free: false, spf: true, dmarc: false, dkim: nil }
module TrackingCampaigns::EmailDomainCheck
  FREE = %w[gmail.com googlemail.com hotmail.com hotmail.es outlook.com outlook.es live.com live.com.mx yahoo.com yahoo.com.mx
            yahoo.es icloud.com me.com aol.com prodigy.net.mx protonmail.com proton.me].freeze
  SELECTORS = %w[google selector1 selector2 default k1 k2 s1 s2 dkim mail smtp mandrill mxvault zoho zmail].freeze
  TIMEOUT = 2
  BUDGET = 5
  CACHE = 'campaigns/email_domain/v2'

  module_function

  def call(email)
    domain = email.to_s.split('@').last.to_s.downcase.strip
    return { domain: domain, free: false, spf: nil, dmarc: nil, dkim: nil } if domain.blank?
    return { domain: domain, free: true, spf: nil, dmarc: nil, dkim: nil } if FREE.include?(domain)

    cached = Rails.cache.read("#{CACHE}/#{domain}")
    return cached if cached

    result = lookup(domain)
    Rails.cache.write("#{CACHE}/#{domain}", result, expires_in: 1.hour) unless result.values_at(:spf, :dmarc, :dkim).all?(&:nil?)
    result
  rescue StandardError => e
    Rails.logger.error "[EmailDomainCheck] #{domain}: #{e.class}: #{e.message}"
    { domain: domain, free: false, spf: nil, dmarc: nil, dkim: nil, error: true }
  end

  def lookup(domain)
    dkim_names = SELECTORS.map { |s| "#{s}._domainkey.#{domain}" }
    answers = fetch_all([domain, "_dmarc.#{domain}", *dkim_names])
    { domain: domain, free: false,
      spf: match(answers[domain]) { |t| t.start_with?('v=spf1') },
      dmarc: match(answers["_dmarc.#{domain}"]) { |t| t.start_with?('v=dmarc1') },
      # true si algún selector común tiene llave; nil si no se encontró (puede usar otro selector).
      dkim: dkim_names.any? { |n| match(answers[n]) { |t| t.start_with?('v=dkim1') || t.include?('p=') } } || nil }
  end

  # { nombre => [TXT…] | nil } — todas a la vez; la que no contestó dentro del tope queda en nil.
  def fetch_all(names)
    threads = names.index_with do |name|
      Thread.new do
        Thread.current.report_on_exception = false
        texts(name)
      end
    end
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + BUDGET
    threads.transform_values { |thread| value_by(thread, deadline) }
  end

  def value_by(thread, deadline)
    left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return thread.value if thread.join([left, 0].max)

    thread.kill
    nil
  rescue StandardError
    nil
  end

  # true / false según los TXT; nil si el DNS no contestó.
  def match(texts, &)
    return nil if texts.nil?

    texts.any? { |t| yield(t.downcase) }
  end

  def texts(name)
    Resolv::DNS.open do |dns|
      dns.timeouts = TIMEOUT
      dns.getresources(name, Resolv::DNS::Resource::IN::TXT).map { |r| r.strings.join }
    end
  rescue StandardError
    nil
  end
end
