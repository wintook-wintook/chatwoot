# C2 (docs/dali_terceros_y_correo_plan.md §3): «quiero conectar mi correo». Con el correo, dice de quién es, qué datos van y qué se hace antes.
#   Support::Checks::EmailSetup.new(account:, user:, grant:, zone:).call(email: 'ventas@acme.com')
# Solo guía: no guarda nada ni pide la contraseña, que se escribe en la pantalla de la bandeja. Para Administradores (T-D8).
class Support::Checks::EmailSetup
  WHERE = 'Ajustes › Bandejas de Entrada › «Añadir Bandeja de Entrada» › Email'.freeze
  EMAIL = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/
  PASSWORD = 'La contraseña se escribe solo en esa pantalla, nunca en este chat.'.freeze

  def initialize(account:, user:, grant:, **)
    @account = account
    @user = user
    @grant = grant
  end

  def call(email: nil)
    raise ArgumentError, "Conectar un correo lo hace un Administrador: pídeselo a #{admins}." unless @grant.admin?

    email = email.to_s[EMAIL] || raise(ArgumentError,
                                       'Pregúntale qué correo quiere conectar (solo la dirección, no la contraseña).')
    Support::Report.new(check: 'email_setup', target: email, findings: [existing(email), *steps(email)].compact)
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "email_setup.#{key}", status: status, title: title, **)
  def admins = @account.administrators.limit(3).pluck(:name).to_sentence(locale: :es).presence || 'tu Administrador'

  def existing(email)
    channels = Channel::Email.where(account_id: @account.id, email: email)
    inbox = @account.inboxes.find_by(channel_type: 'Channel::Email', channel_id: channels.select(:id))
    inbox && finding('exists', 'warn', "Ese correo ya está conectado en la bandeja «#{inbox.name}»", detail: 'Si no funciona, se revisa esa bandeja.')
  end

  def steps(email)
    provider = Support::EmailProviders.for(email)
    return [no_mail(email)] if provider.nil?
    return [unknown, test] if provider.empty?

    [finding('provider', 'ok', "Es un correo de #{provider['name']}"), *(button(provider) || by_password(provider)), test]
  end

  def no_mail(email)
    finding('no_mail', 'warn', "El dominio #{email.split('@').last} no tiene dónde recibir correo",
            action: 'Revisa cómo está escrito; si es correcto, falta configurar el correo del dominio con quien lo administra.')
  end

  def button(provider)
    return unless provider['button'] && Support::EmailProviders.button?(provider['button'])

    [finding('button', 'ok', "Conéctalo con el botón de #{provider['button'].capitalize}: no hay que escribir servidores ni contraseñas",
             action: 'Elige ese botón, entra con ese correo y acepta los permisos.', where: WHERE)]
  end

  def by_password(provider)
    return [microsoft_off] if provider['password'] == false

    [finding('before', 'ok', 'Antes, en tu correo', action: provider['before']),
     finding('data', 'ok', 'Datos para la bandeja', action: PASSWORD, where: "#{WHERE} › «Otros proveedores»",
                                                    detail: "Para recibir (IMAP): #{provider['imap']}. Para enviar (SMTP): #{provider['smtp']}. " \
                                                            'El usuario es el correo completo en los dos.')]
  end

  # Sin el botón no hay forma de leerlo: Microsoft ya no acepta contraseñas.
  def microsoft_off
    finding('microsoft_off', 'fail', 'Microsoft solo deja conectarlo con su botón, y aquí no está activado',
            detail: 'Ya no acepta contraseñas, ni de aplicación. Mientras se activa, el correo puede llegar por reenvío: crea la bandeja y ' \
                    'reenvía tu correo a la dirección que te da.', action: 'Levanta un caso a soporte para pedir que se active.')
  end

  def unknown
    finding('ask_host', 'ok', 'Es un correo con dominio propio en un proveedor que no reconozco',
            detail: 'Pídele a quien te da el correo: servidor y puerto de entrada (IMAP) y de salida (SMTP). Lo más común es IMAP 993 con SSL, y ' \
                    'SMTP 465 con SSL/TLS o 587 con STARTTLS. No le inventes el nombre del servidor.', action: PASSWORD,
            where: "#{WHERE} › «Otros proveedores»")
  end

  def test
    finding('test', 'ok', 'Al terminar, se prueba de ida y vuelta',
            detail: 'Pídeme probar el canal: te mando un correo, lo contestas y vemos si entra y sale.')
  end
end
