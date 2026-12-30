# C2 (docs/dali_terceros_y_correo_plan.md §3): de quién es un correo y cómo se conecta (config/support/email_providers.yml).
#   Support::EmailProviders.for('ventas@acme.com') → { 'key' => 'google', 'name' => …, 'imap' => … }, {} si no lo conoce, nil si el dominio no recibe
# Para un dominio propio consulta en el DNS público a quién le llega su correo (solo se manda el dominio).
module Support::EmailProviders
  LIST = YAML.safe_load(Rails.root.join('config/support/email_providers.yml').read).freeze
  TIMEOUT = 3

  module_function

  def for(email)
    domain = email.to_s.split('@').last.to_s.downcase
    found = LIST.find { |_key, data| data['domains'].include?(domain) } || by_mx(hosts(domain))
    found == :no_mail ? nil : found.to_a.last.to_h.merge('key' => found.to_a.first).compact
  end

  # ¿Está activado aquí el botón de conectar con su cuenta? Lo mismo que mira la pantalla de agregar correo.
  def button?(kind)
    case kind
    when 'google' then ENV['GOOGLE_OAUTH_CLIENT_ID'].present?
    when 'microsoft' then GlobalConfigService.load('AZURE_APP_ID', '').present?
    else false
    end
  end

  def by_mx(hosts)
    return if hosts.nil? # el DNS no contestó: no se sabe
    return :no_mail if hosts.empty?

    LIST.find { |_key, data| hosts.any? { |host| host.match?(Regexp.new(data['mx'], Regexp::IGNORECASE)) } }
  end

  def hosts(domain)
    Resolv::DNS.open do |dns|
      dns.timeouts = TIMEOUT
      dns.getresources(domain, Resolv::DNS::Resource::IN::MX).map { |record| record.exchange.to_s }.compact_blank # «.» = no recibe
    end
  rescue StandardError => e
    Rails.logger.warn("[Support::EmailProviders] #{e.class}")
    nil
  end
end
