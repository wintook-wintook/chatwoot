# frozen_string_literal: true

# ================================================================================
# Plan-Agenda — las tareas agendadas del calendario. Son las mismas de los casos
# (CaseMeeting, siempre con hora); aquí pueden ir solo con su contacto.
# GET    /agenda_items?start=&end=        mis tareas agendadas del rango
# GET    /agenda_items/:id                una (la de un compañero, para editarla si se puede: AgendaEditPermission)
# GET    /agenda_items/cases?contact_id=&organization_id=   casos abiertos para ligar
# GET    /agenda_items/tasks?case_ticket_id= | contact_id=&organization_id=
#        tareas pendientes para «Reportar avance»: las del caso o, sin caso, las rápidas del cliente
# POST   /agenda_items                    alta (con google_event_id: desde ese evento)
# PATCH  /agenda_items/:id                editar o ligar a un caso
# DELETE /agenda_items/:id
# ================================================================================
class Api::V1::Accounts::AgendaItemsController < Api::V1::Accounts::BaseController
  include CancelAndDeleteGuard # cancelar con motivo; borrar solo errores de captura
  include ItemConversionActions # pasarla a tarea
  include TaskReportGuard
  include MeetingParticipantsActions # participantes: «No puedo ir» y avisos
  include AttendeeEmailsParams # invitados por correo (F3 ventana del calendario)
  include AgendaEditPermission # quién la cambia: responsable, Agenda en «Todo» o «Hacer cambios» en Google

  CASES_LIMIT = 50
  FROZEN_MSG = 'Ticket cerrado: no se puede modificar. Reábrelo si necesitas cambiarlo.'

  before_action :set_meeting, only: %i[update destroy to_task] # rubocop:disable Rails/LexicallyScopedActionFilter -- schedule/to_task: ItemConversionActions
  before_action :block_if_frozen, only: %i[update destroy to_task] # rubocop:disable Rails/LexicallyScopedActionFilter -- schedule/to_task: ItemConversionActions
  before_action :lock_closed_meeting, only: :update # realizada, no asistió o cancelada: solo lectura
  before_action :reject_invalid_attendee_emails, only: %i[create update] # F3: correos mal escritos → 422

  def index
    # Las suyas: como responsable o como participante (Cases::Meetings::Participants).
    meetings = Current.account.case_meetings.for_user(current_user.id).where(starts_at: range)
                      .where.not(status: %i[cancelled rescheduled])
                      .includes(:contact, :organization, { participants: :user }, case_ticket: %i[contact organization])
    render json: { agenda_items: meetings.map { |m| item_json(m) } }
  end

  def show
    meeting = Current.account.case_meetings.find(params[:id])
    return render_access_denied unless agenda_visible?(meeting)

    render json: { agenda_item: item_json(meeting, can_edit: agenda_editable?(meeting)) }
  end

  def cases
    filters = { contact_id: params[:contact_id], organization_id: params[:organization_id] }.compact_blank
    open_cases = account_case_tickets.where.not(status: CaseTicket::CLOSED_STATUSES)
    # ?q= busca entre todos los casos abiertos (ligar una tarea sin caso; Cases::TextSearch).
    scope = if params[:q].present? then Cases::TextSearch.call(open_cases, params[:q])
            elsif filters.any? then filters.map { |field, value| open_cases.where(field => value) }.reduce(:or)
            end
    render json: { cases: scope ? scope.order(created_at: :desc).limit(CASES_LIMIT).map { |t| ref_case(t) } : [] }
  end

  def tasks
    render json: { tasks: progress_tasks.order(:sequence, :id).limit(CASES_LIMIT).map { |t| ref_task(t) } }
  end

  # ¿Los participantes ya tienen algo a esa hora? { busy: [{ user_id, name, items: [{ title, start, end }] }] }
  # (sus tareas agendadas en Kontrolya y, si tienen Google conectado, lo ocupado en su calendario).
  def busy
    from = Time.zone.parse(params[:start].to_s)
    to = Time.zone.parse(params[:end].to_s)
    return render(json: { busy: [] }) unless from && to && to > from

    render json: { busy: AgendaItems::Busy.new(Current.account, params[:user_ids], from, to, exclude_id: params[:exclude_id]).call }
  end

  def create
    ticket = find_ticket
    return render json: { error: FROZEN_MSG }, status: :unprocessable_entity if ticket&.frozen_for_edit?

    schedule_error = assignee_schedule_error
    return render json: { error: schedule_error }, status: :forbidden if schedule_error

    meeting = AgendaItems::Creator.new(account: Current.account, user: current_user, attrs: create_attrs,
                                       client: client_for(ticket), organizer: find_assignee,
                                       participant_ids: params[:participant_ids]).call
    render json: { agenda_item: item_json(meeting.reload) }, status: :created
  rescue AgendaItems::Creator::AlreadyLinked
    render json: { error: I18n.t('agenda_items.already_linked') }, status: :unprocessable_entity
  rescue AgendaItems::Creator::AllDayEvent
    render json: { error: I18n.t('agenda_items.all_day') }, status: :unprocessable_entity
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages }, status: :unprocessable_entity
  end

  def update
    return link_to_case if params[:case_ticket_id].present?
    return if %w[held no_show].include?(params[:status].to_s) && missing_task_report?(@meeting)
    return cancel_item if params[:status].to_s == 'cancelled'

    if notifying_participants(@meeting) { @meeting.update(update_attrs) }
      sync_participants(@meeting)
      sync_meeting
      AgendaItems::CoworkerCache.clear(@meeting)
      render json: { agenda_item: item_json(@meeting) }
    else
      render json: { error: @meeting.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    return if delete_restricted?(@meeting, @meeting.organizer_id)

    Cases::Meetings::GoogleMirrorService.new(@meeting).cancel if @meeting.google_event_id.present?
    @meeting.destroy
    head :no_content
  end

  private

  # Cancelar desde el calendario: con motivo, como en el caso.
  def cancel_item
    result = notifying_participants(@meeting) { run_cancellation(@meeting) }
    AgendaItems::CoworkerCache.clear(@meeting)
    render json: { agenda_item: item_json(@meeting.reload), client_notice: result[:notice] }.compact if result
  end

  def range
    from = params[:start].present? ? Time.zone.parse(params[:start]) : Time.current.beginning_of_week
    to = params[:end].present? ? Time.zone.parse(params[:end]) : Time.current.end_of_week
    from..to
  end

  # 2026-12-07 — «Ver» (o «Solo lo suyo» con la de otro) ya no escribe; ver AgendaEditPermission.
  def set_meeting
    @meeting = Current.account.case_meetings.find(params[:id])
    render_access_denied unless agenda_editable?(@meeting)
  end

  def block_if_frozen
    render json: { error: FROZEN_MSG }, status: :unprocessable_entity if @meeting.case_ticket&.frozen_for_edit?
  end

  def find_ticket
    account_case_tickets.find(params[:case_ticket_id]) if params[:case_ticket_id].present?
  end

  # Con caso el cliente sale del caso. Sin él, contacto u organización que pueda ver, o nada.
  def client_for(ticket)
    return { case_ticket: ticket } if ticket

    { contact: (visible_contacts.find(params[:contact_id]) if params[:contact_id].present?),
      organization: (Current.account.organizations.find(params[:organization_id]) if params[:organization_id].present?) }
  end

  # Por defecto, quien agenda.
  def find_assignee
    Current.account.users.find_by(id: params[:assignee_id])
  end

  # F3b «Agendar a» (fix/calendario_google): una tarea agendada para OTRO agente acaba en su
  # Google Calendar → solo si me dio «Hacer cambios». Si no tiene Google, no hay calendario
  # que invadir y se deja como siempre.
  def assignee_schedule_error
    return nil if params[:assignee_id].blank? || params[:assignee_id].to_i == current_user.id

    guard = GoogleCalendarScheduleGuard.new(account: Current.account, viewer: current_user,
                                            agent_id: params[:assignee_id], allow_without_google: true).call
    guard.error
  end

  def visible_contacts
    access_grant.contacts(Current.account.contacts)
  end

  def create_attrs
    params.permit(:title, :description, :starts_at, :ends_at, :location, :is_visit, :calendar_id, :google_event_id)
          .to_h.symbolize_keys.merge(attendee_emails: clean_attendee_emails)
  end

  def update_attrs
    attrs = params.permit(:title, :description, :starts_at, :ends_at, :location, :status, :contact_id)
    # feat/ventana_evento_calendario F3 — invitados por correo también al editar.
    attrs[:attendee_emails] = clean_attendee_emails if params.key?(:attendee_emails)
    attrs.delete(:status) unless CaseMeeting.statuses.key?(attrs[:status].to_s)
    attrs.delete(:contact_id) if @meeting.case_ticket
    attrs[:contact_id] = visible_contacts.find(attrs[:contact_id]).id if attrs[:contact_id].present?
    attrs
  end

  def link_to_case
    ticket = account_case_tickets.find(params[:case_ticket_id])
    return render json: { error: FROZEN_MSG }, status: :unprocessable_entity if ticket.frozen_for_edit?

    render json: { agenda_item: item_json(AgendaItems::Linker.new(@meeting, ticket, current_user).call) }
  end

  # Participantes: los usuarios del equipo que también la ven en su Agenda (si vienen en el pedido).
  def sync_participants(meeting)
    sync_meeting_participants(meeting, params[:participant_ids]) if params.key?(:participant_ids)
  end

  def sync_meeting
    if @meeting.saved_change_to_status? && @meeting.cancelled?
      Cases::MeetingSyncJob.perform_later(@meeting.id, 'cancel')
    elsif @meeting.saved_changes.except('updated_at', 'status').any?
      Cases::MeetingSyncJob.perform_later(@meeting.id, 'update', @meeting.saved_changes.except('updated_at'))
    end
  end

  def item_json(meeting, can_edit: nil)
    { id: meeting.id, title: meeting.title, description: meeting.description, status: meeting.status,
      cancel_reason: meeting.cancel_reason, work_started: Cases::Cancellation.work_started?(meeting),
      series: meeting.case_meeting_series_id.present?,
      start: meeting.starts_at, end: meeting.ends_at, location: meeting.location,
      google_event_id: meeting.google_event_id, google_calendar_id: meeting.google_calendar_id,
      contact: ref(meeting.client_contact), organization: ref(meeting.client_organization),
      case_ticket: meeting.case_ticket && ref_case(meeting.case_ticket),
      organizer: ref(meeting.organizer) }.merge(participation_json(meeting), agenda_item_extras(meeting, can_edit))
  end

  # Si la ve por ser participante (no responsable) y quiénes participan.
  def participation_json(meeting)
    { participating: meeting.organizer_id != current_user.id, participants: participants_json(meeting),
      attendee_emails: Array(meeting.attendee_emails) }
  end

  def ref(record)
    record&.slice(:id, :name)
  end

  # Las del cliente las hace el cliente en su portal: no se les reporta avance aquí.
  def progress_tasks
    pending = Current.account.case_tasks.pending.where.not(audience: :client)
    return pending.where(case_ticket_id: account_case_tickets.where(id: params[:case_ticket_id]).select(:id)) if params[:case_ticket_id].present?

    quick_progress_tasks(pending.where(case_ticket_id: nil))
  end

  # Sin caso: las rápidas del contacto u organización (con Agenda en «solo lo suyo», las suyas).
  def quick_progress_tasks(quick)
    filters = { contact_id: params[:contact_id], organization_id: params[:organization_id] }.compact_blank
    return quick.none if filters.empty?

    quick = quick.where('case_tasks.assignee_id = :me OR case_tasks.requester_id = :me', me: current_user.id) if access_grant.own?(:agenda)
    filters.map { |field, value| quick.where(field => value) }.reduce(:or)
  end

  def ref_task(task)
    { id: task.id, sequence: task.sequence, title: task.title, case_ticket_id: task.case_ticket_id,
      estimated_minutes: task.estimated_minutes }
  end

  def ref_case(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, contact_id: ticket.contact_id, organization_id: ticket.organization_id }
  end
end
