# C1 (docs/dali_terceros_y_correo_plan.md §3): los datos de una bandeja de correo que no van juntos. Nunca lee la contraseña.
#   Support::Checks::EmailConfig.new(channel, where:).findings
# Lo de Microsoft se confirmó en su documentación (diciembre de 2026): IMAP ya no acepta contraseña ni contraseña de aplicación, y el SMTP
# con contraseña se empieza a apagar a fines de enero de 2027.
class Support::Checks::EmailConfig
  MICROSOFT = /(office365|outlook|hotmail|live)\.com\z/i
  # puerto → ¿lleva SSL/TLS directo?
  SMTP_PORTS = { 465 => true, 587 => false }.freeze
  IMAP_PORTS = { 993 => true, 143 => false }.freeze

  def initialize(channel, where: nil)
    @channel = channel
    @where = where
  end

  def findings
    return [] if @channel.google? || @channel.microsoft? # se conectó con su cuenta: no hay datos que escribir

    [microsoft_password, no_smtp, imap_port, smtp_port, other_login].compact
  end

  private

  def finding(key, status, title, **opts)
    Support::Finding.new(code: "channel.email.#{key}", status: status, title: title, where: @where, **opts)
  end

  def microsoft_password
    if @channel.imap_enabled? && @channel.imap_address.to_s.match?(MICROSOFT)
      return finding('microsoft_password', 'fail', 'Microsoft ya no deja leer el buzón con contraseña',
                     detail: 'Tampoco con una contraseña de aplicación.', action: microsoft_action)
    end
    return unless @channel.smtp_enabled? && @channel.smtp_address.to_s.match?(MICROSOFT)

    finding('microsoft_smtp', 'warn', 'Microsoft va a dejar de aceptar el envío con contraseña',
            detail: 'Lo empieza a apagar poco a poco a fines de enero de 2027.', action: microsoft_action)
  end

  def microsoft_action
    return 'Conecta el correo con el botón de Microsoft.' if Support::EmailProviders.button?('microsoft')

    'Se conecta con el botón de Microsoft, que en este sistema no está activado: levanta un caso a soporte para pedirlo.'
  end

  # Lee el buzón, pero no puede contestar desde él.
  def no_smtp
    return if @channel.smtp_enabled?

    if ENV['SMTP_ADDRESS'].blank?
      return finding('no_smtp', 'fail', 'No tiene con qué enviar: falta su SMTP',
                     action: 'Configura el SMTP de la bandeja.')
    end
    return unless @channel.imap_enabled?

    finding('system_smtp', 'warn', 'Lee tu buzón, pero contesta desde el correo del sistema, no desde el tuyo',
            action: 'Si quieres que salga de tu correo, configura el SMTP de la bandeja.')
  end

  def nothing_to_send
    finding('no_smtp', 'fail', 'No tiene con qué enviar: falta su SMTP', action: 'Configura el SMTP de la bandeja.')
  end

  def imap_port
    return unless @channel.imap_enabled?

    wants = IMAP_PORTS[@channel.imap_port.to_i]
    return if wants.nil? || wants == @channel.imap_enable_ssl

    finding('imap_port', 'fail', "El puerto #{@channel.imap_port} del IMAP va #{wants ? 'con' : 'sin'} SSL y está al revés",
            action: 'Lo normal es el puerto 993 con SSL.')
  end

  def smtp_port
    return unless @channel.smtp_enabled?

    wants = SMTP_PORTS[@channel.smtp_port.to_i]
    return if wants.nil? || wants == (@channel.smtp_enable_ssl_tls == true)

    finding('smtp_port', 'fail', "El puerto #{@channel.smtp_port} del SMTP no va con la seguridad elegida",
            action: 'Usa STARTTLS con el puerto 587, o SSL/TLS con el 465.')
  end

  # No siempre es un error: hay quien envía por otro servicio. Por eso no cuenta como problema.
  def other_login
    login = @channel.smtp_login.to_s
    return unless @channel.smtp_enabled? && login.include?('@') && !login.casecmp?(@channel.email.to_s)

    finding('smtp_other_login', 'ok', 'El usuario del SMTP es de otro correo', detail: 'Si tu servidor rechaza el remitente, esta es la razón.')
  end
end
