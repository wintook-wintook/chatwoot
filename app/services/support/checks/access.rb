# Agente de soporte · F17 (docs/agente_soporte_plan.md §10.1): «mi compañero no recibió la invitación / no puede entrar»,
# «no me llegan los avisos».
#   Support::Checks::Access.new(account:, user:, grant:, zone:).call                    → tus avisos (correo y push)
#   …call(person: 'ana@acme.com')                                                    → un compañero (solo Administradores)
# Con lo que ya guarda el sistema: la invitación sin aceptar (confirmed_at), la cuenta suspendida, el rol, las
# preferencias de notificación (notification_settings) y si tiene algún navegador / celular con push permitido.
class Support::Checks::Access
  WHERE_NOTIFICATIONS = 'Perfil › Preferencias de notificación'.freeze
  WHERE_AGENTS = 'Ajustes › Agentes'.freeze
  # Los avisos que más se extrañan, con las palabras de la pantalla.
  KEY_TYPES = { 'conversation_assignment' => 'Una conversación ha sido asignada a ti',
                'conversation_mention' => 'Has sido mencionado en una conversación',
                'assigned_conversation_new_message' => 'Se ha creado un nuevo mensaje en una conversación asignada' }.freeze

  PENDING = 'Pídele que busque el correo de invitación (también en spam o promociones) y abra la liga. Si no le llegó, ' \
            'levanta un caso a soporte para reenviarla.'.freeze
  FORGOT = 'Si no recuerda su contraseña, que use «¿Olvidaste tu contraseña?» al entrar.'.freeze
  NO_DEVICE = 'Dale «Habilitar notificaciones push» y acepta el permiso del navegador (o instala la app en tu celular).'.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(person: nil)
    findings = [suspended_finding, mail_finding].compact
    if person.present?
      raise ArgumentError, 'Solo un Administrador puede revisar el acceso de tus compañeros.' unless @grant.admin?

      findings.concat(person_findings(find_person(person)))
    else
      findings.concat(notification_findings)
    end
    Support::Report.new(check: 'access', target: person.present? ? 'Acceso de tu compañero' : 'Tus avisos', findings: findings)
  end

  private

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def suspended_finding
    return unless @account.suspended?

    finding('access.account_suspended', 'fail', 'Tu cuenta está suspendida', detail: 'Mientras lo esté, nadie del equipo puede entrar.',
                                                                             action: 'Comunícate con Kontrolya (levanta un caso a soporte).')
  end

  def mail_finding
    return unless Support::Checks::System.mail_down?

    finding('access.mail_down', 'fail', 'Los correos que manda el sistema no están saliendo',
            detail: 'Invitaciones, avisos por correo y «olvidé mi contraseña» no llegan.',
            action: 'No es algo que tú hayas hecho: lo revisamos nosotros. Si te urge, levanta un caso a soporte.')
  end

  # ---- un compañero ----
  def find_person(value)
    like = "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s.strip)}%"
    @account.users.where('users.email ILIKE :q OR users.name ILIKE :q', q: like).first ||
      raise(ArgumentError, "No encontré a «#{value}» en tu cuenta: la invitación no se creó o se hizo con otro correo. " \
                           "Agrégalo en #{WHERE_AGENTS}.")
  end

  def person_findings(person)
    head = "#{person.name} (#{person.email})"
    return [pending_finding(person, head)] unless person.confirmed?

    role = "Su rol: #{role_of(person)}."
    unless person.last_sign_in_at
      return [finding('access.person.never_signed_in', 'warn', "#{head} aceptó la invitación pero nunca ha entrado",
                      detail: role, action: FORGOT)]
    end

    [finding('access.person.ok', 'ok', "#{head} puede entrar", detail: "#{role} Entró por última vez el #{at(person.last_sign_in_at)}.")]
  end

  def pending_finding(person, head)
    sent = person.confirmation_sent_at ? "Se le mandó el #{at(person.confirmation_sent_at)}." : 'No hay registro de que se le haya mandado.'
    finding('access.person.invitation_pending', 'warn', "#{head} no ha aceptado su invitación", where: WHERE_AGENTS, action: PENDING,
                                                                                                detail: "#{sent} Hasta aceptarla no puede entrar.")
  end

  def role_of(person)
    grant = Access::Grant.for(@account.account_users.find_by(user: person))
    Support::Checks::Permissions.new(account: @account, user: person, grant: grant).send(:role_name)
  end

  # ---- tus avisos ----
  def notification_findings
    setting = @user.notification_settings.find_by(account_id: @account.id)
    return [finding('access.notifications.none', 'warn', 'No tienes preferencias de notificación', where: WHERE_NOTIFICATIONS)] unless setting

    [email_finding(setting), push_finding(setting)]
  end

  def email_finding(setting)
    off = KEY_TYPES.reject { |type, _label| setting.public_send("email_#{type}") }.values
    return finding('access.notifications.email_ok', 'ok', 'Tus avisos por correo principales están activados') if off.empty?

    finding('access.notifications.email_off', 'warn', 'Tienes apagados avisos por correo', where: WHERE_NOTIFICATIONS,
                                                                                           detail: off.map { |label| "«#{label}»" }.join(', '),
                                                                                           action: 'Actívalos en la columna Correo Electrónico.',
                                                                                           fix: { key: 'own_email_notices' })
  end

  def push_finding(setting)
    if KEY_TYPES.keys.none? { |type| setting.public_send("push_#{type}") }
      return finding('access.notifications.push_off', 'warn', 'Tienes apagados los avisos push', where: WHERE_NOTIFICATIONS,
                                                                                                 action: 'Actívalos en la columna Notificación Push.')
    end
    return finding('access.notifications.push_ok', 'ok', 'Tus avisos push están activados y tienes dónde recibirlos') if devices?

    finding('access.notifications.no_device', 'warn', 'Tienes los avisos push activados, pero ningún navegador ni celular los permite',
            detail: 'El navegador pregunta si permites notificaciones; si dijiste que no, no llegan.', where: WHERE_NOTIFICATIONS,
            action: NO_DEVICE)
  end

  def devices? = @user.notification_subscriptions.exists?

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
