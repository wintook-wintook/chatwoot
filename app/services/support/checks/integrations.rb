# I1 (docs/dali_terceros_y_correo_plan.md §8 bis): «¿mis integraciones están funcionando?», «mi webhook no llega».
#   Support::Checks::Integrations.new(account:, user:, grant:, zone:).call(name: 'Slack')   # sin nombre, todas las conectadas
# Con lo que anota cada envío (Support::ResourceStatus): no manda nada para probar. De la que no deja rastro se dice que está conectada
# y que no se puede saber si funciona; nunca «funciona» sin haberlo visto. Solo Administradores, como la pantalla de Integraciones.
class Support::Checks::Integrations
  WHERE = 'Ajustes › Integraciones › %<name>s'.freeze
  TRACKED = %w[slack dialogflow google_translate].freeze
  # error → [en palabras, qué hacer]
  WEBHOOK_ERRORS = [
    [/\b40[13]\b|unauthorized|forbidden/i, 'el otro sistema rechazó el aviso por permisos',
     'Revisa la llave o el permiso que pide el otro sistema en esa dirección.'],
    [/\b4(04|10)\b|not found/i, 'esa dirección ya no existe', 'Revisa la dirección del webhook con quien administra el otro sistema.'],
    [/\b5\d\d\b/, 'el otro sistema falló al recibir el aviso', 'Pide a quien administra el otro sistema que lo revise.'],
    [/timed? ?out|execution expired/i, 'el otro sistema tardó demasiado en contestar', 'Debe contestar en pocos segundos: pide que lo revisen allá.'],
    [/getaddrinfo|name or service|refused|no route|unreachable/i, 'no se pudo llegar a esa dirección',
     'Revisa que esté bien escrita y que el otro sistema esté prendido.'],
    [/SSL|certificate/i, 'el certificado de seguridad del otro sistema no sirve', 'Pide que renueven su certificado.']
  ].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(name: nil)
    raise ArgumentError, 'Las integraciones las ve un Administrador: pídeselo a él.' unless @grant.admin?

    found = webhooks + hooks + erp
    found = found.select { |title, _finding| title.downcase.include?(name.downcase) } if name.present?
    findings = found.map(&:last).presence || [none(name)]
    Support::Report.new(check: 'integration', target: 'Integraciones', findings: findings)
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "integration.#{key}", status: status, title: title, **)
  def at(time) = Time.zone.parse(time.to_s).in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def failing?(status) = status['last_error_at'].to_s > status['last_ok_at'].to_s

  def none(name)
    title = name.present? ? "No tienes conectada la integración «#{name}»" : 'No tienes integraciones conectadas'
    finding('none', 'ok', title, where: 'Ajustes › Integraciones')
  end

  # Última vez que respondió, desde cuándo falla, o que no hay registro.
  def result(key, title, status, where)
    if status.nil?
      return finding("#{key}.unknown", 'unknown', "#{title} está conectada, pero todavía no hay registro de si funciona",
                     detail: 'Se anota cada vez que se usa.', where: where)
    end
    return finding("#{key}.ok", 'ok', "#{title} funcionó el #{at(status['last_ok_at'])}", where: where) unless failing?(status)

    said, action = yield(status['error'].to_s)
    good = " Funcionó por última vez el #{at(status['last_ok_at'])}." if status['last_ok_at']
    finding("#{key}.failing", 'fail', "#{title} está fallando: #{said}", detail: "Desde el #{at(status['first_error_at'])}.#{good}",
                                                                         action: action, where: where)
  end

  # ---- webhooks: solo el sitio, la dirección completa puede traer llaves ----
  def webhooks
    where = format(WHERE, name: 'Webhooks')
    @account.webhooks.order(:id).map do |webhook|
      title = "El webhook a #{host(webhook.url)}"
      status = Support::ResourceStatus.read('webhook', Webhooks::Trigger.status_id(webhook.url))
      ["Webhook #{host(webhook.url)}", result('webhook', title, status, where) { |error| webhook_error(error) }]
    end
  end

  def host(url)
    URI.parse(url.to_s).host || 'una dirección mal escrita'
  rescue URI::InvalidURIError
    'una dirección mal escrita'
  end

  def webhook_error(error)
    _pattern, *texts = WEBHOOK_ERRORS.find { |pattern, *| error.match?(pattern) }
    texts.presence || ['el envío dio error', 'Si se repite, levanta un caso a soporte.']
  end

  # ---- las demás ----
  def hooks
    @account.hooks.order(:id).to_a.select(&:app).uniq(&:app_id).map { |hook| [hook.app.name, hook_finding(hook, format(WHERE, name: hook.app.name))] }
  end

  def hook_finding(hook, where)
    title = "La integración #{hook.app.name}"
    if hook.disabled?
      return finding('disabled', 'fail', "#{title} se desconectó", detail: 'Pasa cuando el otro servicio rechaza el permiso, o alguien la apagó.',
                                                                   action: 'Vuelve a conectarla.', where: where)
    end
    return openai(title, where) if hook.app_id == 'openai'
    return untracked(title, where) if TRACKED.exclude?(hook.app_id)

    result('hook', title, Support::ResourceStatus.read('hook', hook.id), where) do |error|
      ["el otro servicio contestó con error (#{error.truncate(80)})", 'Vuelve a conectarla; si sigue igual, levanta un caso a soporte.']
    end
  end

  def untracked(title, where)
    finding('untracked', 'unknown', "#{title} está conectada; no puedo saber desde aquí si está funcionando",
            detail: 'Si algo de ella falla, dime qué hiciste y qué error salió.', where: where)
  end

  OPENAI = { 'no_credits' => ['OpenAI se quedó sin saldo', 'Agrega saldo en tu cuenta de OpenAI.'],
             'invalid_key' => ['la llave de OpenAI ya no sirve', 'Pon una llave vigente.'] }.freeze

  def openai(title, where)
    said, action = OPENAI[Kontrolya::AiHealth.current(@account).to_h['cause']]
    return finding('openai.ok', 'ok', "#{title} no tiene fallas registradas", where: where) unless said

    finding('openai.failing', 'fail', "#{title} está fallando: #{said}", action: action, where: where)
  end

  # ---- el ERP con el CRM ----
  def erp
    return [] if @account.crm_setting&.erp_connection.blank?

    name = Crm::Sync::ErpConnection::NAME
    status = Support::ResourceStatus.read('crm_erp', @account.id)
    [["#{name} ERP", result('erp', "La conexión con tu #{name}", status, format(WHERE, name: name)) { |error| erp_error(error) }]]
  end

  def erp_error(error)
    _pattern, title, action = Support::Checks::Knowledge::ERP_KINDS.find { |pattern, *| error.match?(pattern) }
    return ["#{title[0].downcase}#{title[1..]}", action] if title

    [error.truncate(150), 'Revisa los datos de la conexión; si sigue, levanta un caso a soporte.']
  end
end
