# Calendario de los compañeros de la cuenta (fix/calendario_google, F2).
# Todo se consulta con la conexión de Google de QUIEN MIRA (GoogleCalendarCoworkerService):
# Google solo entrega lo que cada compañero compartió. No se expone el correo de los compañeros.
#
# 2026-12-02 — además de Google, las tareas agendadas de Kontrolya del compañero (responsable o
# participante), si el rol de quien mira ve la Agenda de todos (lo mismo que «Día de:»). Así se
# ven también los compañeros sin Google y lo que no llegó a Google; sin repetir lo que ya está allá.
class Api::V1::Accounts::GoogleCalendar::CoworkersController < Api::V1::Accounts::BaseController
  HIDDEN_STATUSES = %i[cancelled rescheduled].freeze

  before_action :require_integration
  before_action :build_coworker_service

  # GET /google_calendar/coworkers
  # Estado de cada compañero de la cuenta (para el panel «Compañeros» y «Agendar a»).
  def index
    now = Time.current
    rows = coworker_users.map { |user| coworker_status(user, now) }
    render json: { coworkers: rows, google_email: @integration&.google_email, team_agenda: team_agenda? }
  end

  # GET /google_calendar/coworkers/events?agent_ids[]=&start=&end=
  # Eventos de los compañeros palomeados, ya recortados por Google según lo compartido.
  def events
    ids = Array(params[:agent_ids]).map(&:to_i) & coworker_users.map(&:id)
    results = google_results(ids)
    results = with_kontrolya_items(results, ids) if team_agenda?
    render json: { coworkers: with_agenda_items(results).map { |r| r.except(:google_email) } }
  end

  private

  def coworker_status(user, now)
    integration = integrations_by_user[user.id]
    kontrolya_busy = agenda_busy_ids(now).include?(user.id)
    # Sin Google del compañero, o sin el mío (entonces no sé qué me comparte).
    unless integration && @coworker_service
      return status_row(user.id, integration ? 'viewer_not_connected' : 'not_connected', busy_now: kontrolya_busy)
    end

    result = @coworker_service.fetch(integration, time_min: now.beginning_of_day, time_max: now.end_of_day)
    status_row(user.id, result[:access], can_schedule: result[:can_schedule], busy_now: kontrolya_busy || busy_at?(result[:events], now))
  end

  def google_results(ids)
    return [] unless @coworker_service

    integrations = integrations_by_user.values_at(*ids).compact
    @coworker_service.fetch_many(integrations, time_min: time_min, time_max: time_max)
  end

  # Mismo permiso que «Día de:» y la Agenda de otros: Agenda en «todo» o «ver» (no «solo lo suyo»).
  def team_agenda?
    access_grant.allowed?(:agenda) && !access_grant.own?(:agenda)
  end

  # Tareas agendadas de Kontrolya de cada compañero en el rango (responsable o participante).
  # Las que ya vinieron de Google (su espejo) no se repiten. Los compañeros sin Google
  # (o sin compartir) se agregan solo con lo de Kontrolya.
  def with_kontrolya_items(results, ids)
    by_agent = results.index_by { |r| r[:agent_id] }
    ids.filter_map do |agent_id|
      row = by_agent[agent_id] || { agent_id: agent_id, access: integrations_by_user[agent_id] ? 'viewer_not_connected' : 'not_connected',
                                    can_schedule: false, events: [] }
      google_ids = Array(row[:events]).to_set { |e| e[:id] }
      extra = kontrolya_items_for(agent_id).reject { |m| m.google_event_id.present? && google_ids.include?(m.google_event_id) }
      row.merge(events: Array(row[:events]) + extra.map { |m| kontrolya_event(m) })
    end
  end

  def kontrolya_items_for(agent_id)
    Current.account.case_meetings.for_user(agent_id).where(starts_at: time_min..time_max)
           .where.not(status: HIDDEN_STATUSES).includes(:contact, :organization, :participants, case_ticket: %i[contact organization])
  end

  def kontrolya_event(meeting)
    client = meeting.client_contact || meeting.client_organization
    { id: "agenda-#{meeting.id}", summary: meeting.title, description: meeting.description, location: meeting.location,
      start: meeting.starts_at.iso8601, end: meeting.ends_at.iso8601, all_day: false, private: false,
      recurring_event_id: nil, guests: Array(meeting.attendee_emails).size, source: 'kontrolya',
      client_name: client&.name, agenda_item: agenda_item_ref(meeting) }
  end

  # Compañeros con una tarea agendada de Kontrolya en este momento (solo si su rol ve la Agenda de todos).
  def agenda_busy_ids(now)
    return Set.new unless team_agenda?

    @agenda_busy_ids ||= Current.account.case_meetings.where(starts_at: ..now, ends_at: now..).where.not(status: HIDDEN_STATUSES)
                                .includes(:participants).flat_map { |m| [m.organizer_id, *m.participants.map(&:user_id)] }.compact.to_set
  end

  # feat/ventana_evento_calendario F5 — si el evento del compañero es una tarea agendada (sigue
  # agendada), lo mínimo para «Cancelar tarea agendada» con la ventana de motivo.
  def with_agenda_items(results)
    ids = results.flat_map { |r| Array(r[:events]).reject { |e| e[:agenda_item] }.pluck(:id) }
    meetings = Current.account.case_meetings.scheduled.where(google_event_id: ids).index_by(&:google_event_id)
    return results if meetings.empty?

    results.map do |r|
      r.merge(events: Array(r[:events]).map { |e| link_meeting(e, meetings) })
    end
  end

  def link_meeting(event, meetings)
    meeting = meetings[event[:id]]
    meeting && !event[:agenda_item] ? with_meeting(event, meeting) : event
  end

  # Con permiso de ver la Agenda de todos, la tarea se ve con su título y descripción aunque
  # Google solo comparta «ocupado».
  def with_meeting(event, meeting)
    event = event.merge(agenda_item: agenda_item_ref(meeting))
    return event unless team_agenda?

    event.merge(summary: event[:summary].presence || meeting.title, private: false,
                description: event[:description].presence || meeting.description)
  end

  def agenda_item_ref(meeting)
    { id: meeting.id, title: meeting.title, series: meeting.case_meeting_series_id.present?,
      work_started: Cases::Cancellation.work_started?(meeting),
      has_client: (meeting.client_contact || meeting.client_organization || meeting.case_ticket).present? }
  end

  # Sin Google, quien ve la Agenda de todos sigue viendo lo de Kontrolya de sus compañeros.
  def require_integration
    @integration = current_user.user_calendar_integrations.find_by(account: Current.account)
    return if @integration || team_agenda?

    render json: { error: 'Google Calendar not connected' }, status: :unprocessable_entity
  end

  # Si el permiso de Google de quien mira venció, no hay nada que consultar: pedir reconectar.
  def build_coworker_service
    return unless @integration

    @coworker_service = GoogleCalendarCoworkerService.new(
      viewer_integration: @integration,
      viewer_service: GoogleCalendarService.new(@integration)
    )
  rescue StandardError => e
    Rails.logger.warn "[GoogleCalendarCoworkers] user #{current_user.id}: #{e.message}"
    render json: { error: 'reconnect' }, status: :unprocessable_entity
  end

  def coworker_users
    @coworker_users ||= Current.account.users.where.not(id: current_user.id).order(:name).to_a
  end

  def integrations_by_user
    @integrations_by_user ||= UserCalendarIntegration.where(account: Current.account, user_id: coworker_users.map(&:id))
                                                     .index_by(&:user_id)
  end

  def status_row(agent_id, access, can_schedule: false, busy_now: false)
    # agenda: también se ven sus tareas agendadas de Kontrolya (mi rol ve la Agenda de todos).
    { agent_id: agent_id, access: access, can_schedule: can_schedule, busy_now: busy_now, agenda: team_agenda? }
  end

  # Ocupado ahora = algún evento con hora que cubre este momento (los de todo el día no cuentan).
  def busy_at?(events, now)
    events.any? do |e|
      next false if e[:all_day] || e[:start].blank? || e[:end].blank?

      Time.zone.parse(e[:start]) <= now && now < Time.zone.parse(e[:end])
    end
  end

  def time_min
    params[:start].present? ? Time.zone.parse(params[:start]) : Time.current.beginning_of_week
  end

  def time_max
    params[:end].present? ? Time.zone.parse(params[:end]) : Time.current.end_of_week
  end
end
