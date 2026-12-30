# Agente de soporte · F15 (docs/agente_soporte_plan.md §10.1): «mi tarea agendada no aparece en Google», «no le llegó la
# invitación», «no veo el calendario de mi compañero».
#   Support::Checks::Calendar.new(account:, user:, grant:, zone:).call                      → tu conexión y tus tareas
#   …call(meeting: 'Visita a Acme')                                                         → una tarea agendada a fondo
#   …call(coworker: 'Ana')                                                                  → por qué no ves su calendario
# Las tareas, con lo que ya guarda el sistema (sync_status / sync_error). La conexión, los calendarios y lo que compartió un compañero se le
# preguntan a Google en ese momento, solo para leer y con la conexión de quien pregunta (GO2, Support::GoogleLive).
class Support::Checks::Calendar
  RECENT = 30.days
  STUCK = 15.minutes
  WHERE = 'Agenda › Calendario'.freeze
  # El error de Google en palabras (el texto original va en el detalle).
  ERRORS = [
    [/invalid_grant|Token refresh failed|401|unauthorized/i, 'Google ya no acepta tu conexión',
     'Vuelve a conectar tu Google Calendar con «Reconectar».'],
    [/403|forbidden|insufficient/i, 'Google no dio permiso para escribir en ese calendario',
     'Reconecta aceptando todos los permisos, o elige un calendario donde puedas hacer cambios.'],
    [/404|not ?found/i, 'Ese calendario ya no existe en Google', 'Elige otro calendario al agendar.']
  ].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(meeting: nil, coworker: nil)
    return report('Tarea agendada', meeting_findings(find_meeting(meeting))) if meeting.present?
    return report('Calendario de tu compañero', coworker_findings(find_coworker(coworker))) if coworker.present?

    report('Tu calendario', [feature_finding, connection_finding, *google_findings, *push_finding, *meetings_findings].compact)
  end

  private

  def report(target, findings) = Support::Report.new(check: 'calendar', target: target, findings: findings)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def integration_of(user) = UserCalendarIntegration.find_by(account_id: @account.id, user_id: user.id)
  def mine = @mine ||= integration_of(@user)
  def live = @live ||= Support::GoogleLive.new(mine)
  def feature? = @account.feature_enabled?('google_calendar')

  def feature_finding
    return if feature?

    finding('calendar.feature_off', 'warn', 'Tu cuenta no tiene Google Calendar activado',
            detail: 'Las tareas agendadas quedan solo en el sistema y no se manda invitación por correo.',
            action: 'Pídeselo a Kontrolya (levanta un caso a soporte).')
  end

  def connection_finding
    return unless feature?
    return google_failing || finding('calendar.connected', 'ok', "Tu Google Calendar está conectado (#{mine.google_email})") if mine

    finding('calendar.not_connected', 'warn', 'No has conectado tu Google Calendar',
            detail: 'Lo que agendes queda solo en el sistema: no llega a tu Google ni manda invitación.',
            action: 'Conéctalo con «Conectar cuenta de Google».', where: WHERE)
  end

  def google_findings = feature? && mine ? Support::Checks::GoogleCalendars.new(mine, live.calendars).findings : []

  # GO0 y GO2: lo que Google acaba de contestar (o contestó al abrir el calendario).
  def google_failing
    live.calendars
    status = Support::ResourceStatus.read('google', mine.id)
    return unless status && status['last_error_at'].to_s > status['last_ok_at'].to_s

    kind = GoogleErrorReason.kind(status['error'])
    finding('calendar.google_error', 'fail', "Tu calendario no se está viendo: #{GoogleErrorReason.text(kind) || 'Google respondió con error.'}",
            detail: "Desde el #{at(Time.zone.parse(status['first_error_at'] || status['last_error_at']))}.",
            action: GoogleErrorReason.action(kind) || 'Usa «Reconectar»; si sigue, levanta un caso a soporte.', where: WHERE)
  end

  # Sin el aviso de Google vigente, lo que cambies en Google tarda en verse aquí.
  def push_finding
    return [] unless mine&.push_expires_at && mine.push_expires_at < Time.current

    [finding('calendar.push_expired', 'warn', 'Los cambios que haces en Google tardan en llegar al sistema',
             detail: "El aviso de cambios de Google venció el #{at(mine.push_expires_at)}; se renueva solo al agendar.",
             action: 'Si urge, usa «Reconectar».', where: WHERE)]
  end

  # ---- tus tareas agendadas ----
  def my_meetings = CaseMeeting.where(account_id: @account.id, organizer_id: @user.id, created_at: RECENT.ago..)

  def meetings_findings
    failed = my_meetings.sync_failed.where.not(status: :cancelled).order(starts_at: :desc)
    list = failed.group_by { |item| error_kind(item.sync_error).first }.map { |title, items| failed_finding(title, items) }
    list.concat(waiting_findings)
    list.presence || [finding('calendar.meetings.ok', 'ok', 'Tus tareas agendadas de los últimos 30 días llegaron a Google')]
  end

  # Atoradas sin mandarse y las que quedaron solo aquí por no tener Google conectado.
  def waiting_findings
    stuck = my_meetings.sync_pending.where(updated_at: ...STUCK.ago).count
    local = feature? && mine.nil? ? my_meetings.sync_local_only.count : 0
    [(stuck_finding(stuck) if stuck.positive?), (local_finding(local) if local.positive?)].compact
  end

  def failed_finding(title, items)
    _title, action = error_kind(items.first.sync_error)
    names = items.first(3).map { |item| "«#{item.title}» (#{at(item.starts_at)})" }.join(', ')
    finding('calendar.meetings.failed', 'fail', "#{tasks(items.size)} no #{items.size == 1 ? 'llegó' : 'llegaron'} a Google: #{title}",
            detail: "#{names}. Error: #{items.first.sync_error.to_s.truncate(160)}", action: action, where: WHERE)
  end

  def stuck_finding(count)
    finding('calendar.meetings.stuck', 'warn', "#{tasks(count)} #{count == 1 ? 'sigue' : 'siguen'} sin mandarse a Google",
            detail: 'Llevan más de 15 minutos esperando.', action: 'Ábrela y guárdala de nuevo; si sigue igual, levanta un caso.')
  end

  def local_finding(count)
    finding('calendar.meetings.local_only', 'warn', "#{tasks(count)} #{count == 1 ? 'quedó' : 'quedaron'} solo en el sistema",
            detail: 'Se agendaron cuando no tenías Google Calendar conectado.', action: 'Conéctalo; las nuevas ya llegarán.', where: WHERE)
  end

  def tasks(count) = count == 1 ? '1 tarea agendada' : "#{count} tareas agendadas"

  TEMPORARY = %i[limit down ours].freeze

  def error_kind(error)
    kind = GoogleErrorReason.kind(error)
    return [GoogleErrorReason.text(kind).delete_suffix('.'), GoogleErrorReason.action(kind)] if TEMPORARY.include?(kind)

    found = ERRORS.find { |pattern, _title, _action| error.to_s.match?(pattern) }
    found ? found.drop(1) : ['Google respondió con error', 'Ábrela y guárdala de nuevo; si sigue, levanta un caso a soporte.']
  end

  # ---- una tarea a fondo ----
  def find_meeting(value)
    scope = CaseMeeting.where(account_id: @account.id).order(starts_at: :desc)
    scope = scope.where(organizer_id: @user.id) unless @grant.admin?
    found = value.to_s.match?(/\A\d+\z/) ? scope.find_by(id: value) : nil
    found || scope.find_by('title ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%") ||
      raise(ArgumentError, 'No encontré esa tarea agendada (busco las que tú organizas).')
  end

  def meeting_findings(item)
    head = "«#{item.title}» del #{at(item.starts_at)}"
    return [finding('calendar.meeting.cancelled', 'ok', "#{head} está cancelada")] if item.cancelled?

    [meeting_sync(item, head), organizer_finding(item)].compact
  end

  def meeting_sync(item, head)
    case item.sync_status
    when 'synced' then finding('calendar.meeting.synced', 'ok', "#{head} está en Google",
                               detail: "Invitados: #{Array(item.attendee_emails).join(', ').presence || 'nadie'}.")
    when 'failed'
      title, action = error_kind(item.sync_error)
      finding('calendar.meeting.failed', 'fail', "#{head} no llegó a Google: #{title}", detail: item.sync_error.to_s.truncate(300),
                                                                                        action: action, where: WHERE)
    when 'local_only' then finding('calendar.meeting.local_only', 'warn', "#{head} vive solo en el sistema",
                                   detail: 'Su organizador no tenía Google Calendar conectado (o la cuenta no lo tiene activado).')
    else finding('calendar.meeting.pending', 'warn', "#{head} todavía no se manda a Google")
    end
  end

  def organizer_finding(item)
    organizer = item.organizer_id && User.find_by(id: item.organizer_id)
    return if organizer.nil? || integration_of(organizer)

    finding('calendar.meeting.organizer_not_connected', 'warn', "Su organizador (#{organizer.name}) no tiene Google Calendar conectado",
            action: 'Que lo conecte en Agenda › Calendario; o agéndala a nombre de alguien que sí.')
  end

  # ---- el calendario de un compañero ----
  def find_coworker(value)
    @account.users.where('users.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%").first ||
      raise(ArgumentError, 'No encontré a ese compañero en tu cuenta.')
  end

  def coworker_findings(user)
    theirs = integration_of(user)
    unless mine
      return [finding('calendar.coworker.you_not_connected', 'fail', 'No has conectado tu Google Calendar',
                      detail: 'Los calendarios de tus compañeros se ven con TU conexión de Google.', where: WHERE)]
    end
    unless theirs
      return [finding('calendar.coworker.not_connected', 'warn', "#{user.name} no ha conectado su Google Calendar",
                      action: 'Pídele que lo conecte en Agenda › Calendario.')]
    end

    seen = live.shared(theirs.google_email)
    return [google_failing || sharing_finding(user, theirs)] unless seen

    [Support::Checks::GoogleCalendars.shared(user, seen)]
  end

  def sharing_finding(user, theirs)
    finding('calendar.coworker.sharing', 'unknown', "Lo que ves de #{user.name} lo decide lo que te compartió en Google",
            detail: "Se consulta su calendario (#{theirs.google_email}) con tu cuenta (#{mine.google_email}). Si no lo ves o lo " \
                    'ves sin títulos, no te lo ha compartido o solo te compartió «ver si está libre».',
            action: "Pídele a #{user.name} que te lo comparta desde «Compartir mi calendario» (para agendarle: «Hacer cambios»).",
            where: WHERE)
  end

  def finding(code, status, title, **opts) = Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where))
end
