# T1 y T2 (docs/dali_terceros_y_correo_plan.md §4): ¿el proveedor está fallando, o es la cuenta de quien pregunta? Lo calcula el código, no la IA.
#   Support::ProviderOutage.new('whatsapp').verdict → :down (es el proveedor) · :ours (fallan varios a la vez) · :unsure · nil (nada)
# Cuenta en cuántas empresas falló el SERVICIO en los últimos minutos. Lo que rechaza una cuenta (saldo, permiso, plantilla, contraseña) no cuenta.
# Quien lo usa solo recibe el resultado: nunca cuántas ni cuáles empresas (T-D6). El correo queda fuera: cada quien tiene su servidor.
class Support::ProviderOutage
  WINDOW = 30.minutes
  COMPANIES = 3
  SCANNED = 3_000
  NAMES = { 'whatsapp' => 'WhatsApp (Meta)', 'facebook_page' => 'Messenger (Meta)', 'instagram' => 'Instagram (Meta)', 'telegram' => 'Telegram',
            'twilio' => 'Twilio', 'tiktok' => 'TikTok', 'line' => 'LINE', 'openai' => 'OpenAI' }.freeze
  META = %w[whatsapp facebook_page instagram].freeze
  # Códigos con los que el proveedor dice «soy yo». Los límites por ir muy rápido son de cada cuenta.
  SERVICE_CODES = { 'whatsapp' => %w[131000 131016 131057 133004 1 2], 'facebook_page' => %w[1 2], 'instagram' => %w[1 2],
                    'twilio' => %w[20500 20503] }.freeze
  SERVICE_TEXT = Regexp.union(/\b50[0234]\b/, /service unavailable|temporarily unavailable|internal server error|bad gateway|overloaded/i,
                              /timed? ?out|execution expired|connection (refused|reset)|ECONN|getaddrinfo/i)

  # ¿Se cayó el servicio (y no la cuenta)?
  def self.service_fault?(provider, error)
    code, = Support::ErrorCatalog.parse(provider, error)
    SERVICE_CODES[provider].to_a.include?(code.to_s) || (!Support::ErrorCatalog.known?(provider, code) && error.to_s.match?(SERVICE_TEXT))
  end

  # Antes de culpar a nadie: ¿nuestros envíos van al día?
  def self.queues_ok?
    %w[critical high medium default].all? { |name| Sidekiq::Queue.new(name).latency < Support::Checks::System::LATE }
  rescue StandardError
    false
  end

  # Lo que se le dice a la persona; nil si no hay nada que decir.
  def self.finding(provider, zone: Time.zone) = new(provider, zone: zone).finding

  def initialize(provider, zone: Time.zone)
    @provider = provider
    @zone = zone
  end

  def verdict
    return @verdict if defined?(@verdict)

    companies = faults.transform_values { |rows| rows.map(&:first).uniq.size }
    down = companies.select { |_provider, count| count >= COMPANIES }.keys
    @verdict = general(down) || (:unsure if companies[@provider].to_i.positive?)
  end

  def finding
    return if verdict.nil? || !self.class.queues_ok?

    send(verdict)
  end

  private

  # Dos o más de Meta a la vez es Meta; de dueños distintos, lo más probable es que sea nuestro.
  def general(down)
    return :ours if down.size > 1 && (down - META).any?

    :down if down.include?(@provider)
  end

  def name = NAMES.fetch(@provider, @provider)
  def build(code, status, title, **) = Support::Finding.new(code: code, status: status, title: title, **)

  def down
    since = faults[@provider].map(&:last).min.in_time_zone(@zone).strftime('%H:%M')
    build('system.provider.down', 'fail', "#{name} está fallando#{' a ratos' if working?}: no es tu configuración",
          detail: ["Se ve desde las #{since}.", published].compact.join(' '),
          action: 'No cambies nada en tu cuenta: hay que esperar a que se recupere. Después se pueden reintentar los mensajes.')
  end

  def ours
    build('system.provider.many', 'fail', 'Están fallando varios servicios a la vez: lo más probable es que sea nuestro',
          action: 'No es algo que tú hayas hecho: lo revisamos nosotros. Levanta un caso a soporte.')
  end

  def unsure
    said = published
    build('system.provider.unsure', said ? 'warn' : 'unknown', "#{name} contestó con una falla de su servicio",
          detail: said || 'Con lo que se ve no se puede asegurar si es general o solo de tu cuenta.', action: 'Vuelve a intentarlo en unos minutos.')
  end

  def published = (Support::StatusPage.trouble?(@provider) ? 'El propio proveedor lo publica en su página de estado.' : nil)

  # proveedor → [[empresa, hora], …]
  def faults
    @faults ||= Rails.cache.fetch('support:provider_faults', expires_in: 1.minute) { messages.merge(openai) }
  end

  def messages
    rows = recent.where(status: :failed).includes(:inbox).limit(SCANNED).filter_map do |message|
      provider = Support::ErrorCatalog.provider_for(message.inbox)
      [provider, message.account_id, message.created_at] if NAMES.key?(provider) && self.class.service_fault?(provider, message.external_error)
    end
    rows.group_by(&:first).transform_values { |list| list.map { |row| row.drop(1) } }
  end

  def openai
    rows = SupportInternalError.where(last_at: WINDOW.ago..).where("error_class ~ 'OpenAI HTTP 5'").where.not(account_id: nil).pluck(:account_id,
                                                                                                                                     :last_at)
    rows.any? ? { 'openai' => rows } : {}
  end

  def recent = Message.where(created_at: WINDOW.ago.., message_type: :outgoing, private: false)

  # ¿Algún mensaje sí salió por el mismo proveedor después de empezar a fallar?
  def working?
    return false if @provider == 'openai'

    since = faults[@provider].map(&:last).min
    recent.where(created_at: since.., status: %i[sent delivered read]).includes(:inbox).limit(200)
          .any? { |message| Support::ErrorCatalog.provider_for(message.inbox) == @provider && message.source_id.present? }
  end
end
