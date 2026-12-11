# frozen_string_literal: true

# Pestaña «Pendientes» del contacto y de la organización (2026-12-11): en una línea, qué onda con sus tareas.
#   vencidas · hoy · próximas · sin fecha (las nuestras), agendadas sin reporte, las que espera el cliente,
#   las que se repiten y la próxima cosa que toca.
# Usa los mismos filtros que la bandeja (Cases::TasksInboxQuery): sus casos, lo suyo sin caso y, en la
# organización, lo de sus contactos. only_user_id: con Agenda en «solo lo suyo», solo lo de esa persona.
class Cases::ClientPending
  # owner: { contact_id:, organization_id: } (uno o los dos: la organización con «Contacto:» elegido).
  def initialize(account:, user:, owner:, only_user_id: nil, zone: nil)
    @account = account
    @user = user
    @owner = owner.to_h.symbolize_keys.slice(:contact_id, :organization_id).compact_blank
    @only_user_id = only_user_id
    @zone = zone || Time.zone
  end

  def call
    return {} if @owner.empty?

    ours = tasks.where.not(audience: :client)
    task_counts(ours).merge(
      meetings: meetings.count, # agendadas sin reporte: las que vienen y las pasadas que nadie reportó
      client_waiting: @only_user_id ? 0 : tasks.for_client.count,
      recurring: recurrences.count,
      next: next_item(ours)
    ).then { |data| data.merge(total: data.values_at(:overdue, :today, :upcoming, :no_due, :meetings, :client_waiting).sum) }
  end

  # Las series activas o en pausa ligadas al cliente (directo o por uno de sus casos).
  def recurrences
    scope = @account.task_recurrences.where.not(status: 'ended')
    scope = scope.where(assignee_id: @only_user_id) if @only_user_id
    query = Cases::TasksInboxQuery::TaskScope.new(account: @account, current_user: @user, params: {})
    scope.where(id: recurrence_ids(scope, query))
  end

  private

  def task_counts(ours)
    now = Time.current
    end_of_today = now.in_time_zone(@zone).end_of_day
    { overdue: ours.where(due_at: ...now).count, today: ours.where(due_at: now..end_of_today).count,
      upcoming: ours.where('case_tasks.due_at > ?', end_of_today).count, no_due: ours.where(due_at: nil).count }
  end

  def params_for(extra = {})
    ActiveSupport::HashWithIndifferentAccess.new(@owner.merge(assignee_id: @only_user_id || 'all').merge(extra))
  end

  def tasks
    @tasks ||= Cases::TasksInboxQuery::TaskScope.new(account: @account, current_user: @user, params: params_for).filtered
  end

  def meetings
    Cases::TasksInboxQuery::MeetingScope.new(account: @account, current_user: @user, params: params_for).filtered
  end

  def upcoming_meetings = meetings.where(starts_at: Time.current..)

  # Lo que sigue: la tarea con la fecha más cercana desde hoy o la próxima agendada.
  def next_item(ours)
    task = ours.where(due_at: Time.current.in_time_zone(@zone).beginning_of_day..).order(:due_at).first
    meeting = upcoming_meetings.order(:starts_at).first
    item = [task && [task.due_at, task.title, 'task'], meeting && [meeting.starts_at, meeting.title, 'meeting']].compact.min_by(&:first)
    item && { at: item[0], title: item[1], kind: item[2] }
  end

  def recurrence_ids(scope, query)
    owner = @owner.slice(:contact_id).presence || @owner # con «Contacto:» elegido, solo lo de esa persona
    ids = scope.where(owner).or(scope.where(case_ticket_id: query.client_tickets(owner))).pluck(:id)
    return ids if owner.key?(:contact_id)

    contacts = Contact.where(account_id: @account.id, organization_id: @owner[:organization_id]).select(:id)
    ids + scope.where(contact_id: contacts).or(scope.where(case_ticket_id: query.client_tickets(contact_id: contacts))).pluck(:id)
  end
end
