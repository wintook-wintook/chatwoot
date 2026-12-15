# frozen_string_literal: true

# Asistente (Dali) — cómo se le cuentan al modelo los registros (casos, contactos,
# tareas, agenda, actividad): pocos datos, fechas en la hora local del usuario.
module Assistant::ToolRefs
  # Plan-Organizador-Sectores §8 — lo que Dali contesta si la capacidad está apagada.
  def capability_off_hint(key)
    { available: false, hint: I18n.t('capabilities.turned_off', name: Kontrolya::Capabilities::CATALOG.dig(key.to_s, 'name')) }
  end

  private

  # Los registros de un grupo de GlobalSearch con su ref y en qué campo apareció (`match`).
  def with_match(group, scope)
    records = scope.where(id: group[:items].pluck(:id)).index_by(&:id)
    group[:items].filter_map do |item|
      record = records[item[:id]]
      record && yield(record).merge(match: item[:match]).compact
    end
  end

  def open_cases_of(contact)
    cases.where(contact_id: contact.id).where.not(status: CaseTicket::CLOSED_STATUSES)
         .order(updated_at: :desc).limit(10).map { |t| case_ref(t) }
  end

  # get_contact: el resumen de sus pendientes y la lista.
  def contact_pending(contact) = { pending_summary: pending_summary_of(contact), pending_tasks: pending_tasks_of(contact) }

  # Sus pendientes como en su pestaña «Pendientes»: las suyas sin caso y las de sus casos, la más urgente primero.
  def pending_tasks_of(contact)
    scope = Cases::TasksInboxQuery::TaskScope.new(account: @account, current_user: @user,
                                                  params: { contact_id: contact.id, assignee_id: 'all' }.with_indifferent_access).filtered
    visible_items(scope, :assignee_id).order(Arel.sql('case_tasks.due_at ASC NULLS LAST')).limit(10).map { |t| task_ref(t) }
  end

  # Cuántas vencidas, de hoy, próximas… y lo que sigue (lo mismo que la línea de «Pendientes»).
  def pending_summary_of(contact)
    only = @user.id if !@grant.admin? && @grant.own?(:agenda)
    data = Cases::ClientPending.new(account: @account, user: @user, owner: { contact_id: contact.id }, only_user_id: only).call
    data.merge(next: data[:next] && { title: data[:next][:title], at: local(data[:next][:at]), kind: data[:next][:kind] })
  end

  def upcoming_of(contact)
    visible_items(@account.case_meetings.scheduled.where(contact_id: contact.id, starts_at: Time.current..), :organizer_id)
      .order(:starts_at).limit(10).map { |m| meeting_ref(m) }
  end

  def conversations_of(contact)
    @grant.conversations(contact.conversations.where(account_id: @account.id))
          .order(last_activity_at: :desc).limit(8).map do |c|
      { id: c.display_id, inbox: c.inbox&.name, status: c.status, last_activity: local(c.last_activity_at) }
    end
  end

  def contact_ref(contact)
    { id: contact.id, name: client_name(contact), email: contact.email, phone: contact.phone_number,
      organization: contact.try(:organization)&.name }
  end

  # Nombre con apellidos (2026-12-10: con solo `name` salía «Pedro» y Dali creía que «Pedro Ramírez» no existía).
  def client_name(contact) = [contact.name, contact.middle_name, contact.last_name].compact_blank.join(' ')

  # La ficha de un contacto: además, las otras organizaciones con las que trabaja (2026-12-09).
  def contact_detail_ref(contact) = contact_ref(contact).merge(also_works_with: contact.also_works_with_line).compact

  def case_ref(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, status: ticket.status,
      type: ticket.case_type&.name, class: ticket.case_type&.case_class,
      contact: ticket.contact && { id: ticket.contact_id, name: client_name(ticket.contact) } }
  end

  def commercial(ticket)
    return nil unless ticket.case_type&.case_class == 'commercial'

    amount = (ticket.try(:amount)&.to_s if @grant.can?(:see_amounts)) # sin «ver montos», sin monto (como la pantalla)
    { amount: amount, currency: ticket.try(:currency), probability: ticket.try(:probability),
      expected_close_at: ticket.try(:expected_close_at)&.to_s, outcome: ticket.try(:outcome) }
  end

  # El día en que vence una tarea (sin hora: vence al final de ese día).
  def due_on(time) = time&.in_time_zone(@zone)&.strftime('%Y-%m-%d')

  def task_ref(task)
    { id: task.id, title: task.title, due_on: due_on(task.due_at), # una tarea vence en un día, sin hora
      case: task.case_ticket&.folio, contact: task.contact&.name }
  end

  def meeting_ref(meeting)
    { id: meeting.id, title: meeting.title, starts_at: local(meeting.starts_at), status: meeting.status,
      case: meeting.case_ticket&.folio, contact: meeting.contact&.name || meeting.case_ticket&.contact&.name }
  end

  def conversation_ref(ref)
    { id: ref[:display_id], inbox: ref[:inbox_name], primary: ref[:primary], subject: ref[:subject] }.compact
  end

  def conversation_label(conversation)
    return "Chat interno · #{room_name(conversation)}" if conversation.internal?

    "##{conversation.display_id} · #{conversation.inbox&.name} · #{conversation.contact&.name}"
  end

  def summary_text(summary)
    { next_task: summary[:next_task] && { title: summary[:next_task][:title], due_on: due_on(summary[:next_task][:due_at]) },
      next_meeting: summary[:next_meeting] && { title: summary[:next_meeting][:title], starts_at: local(summary[:next_meeting][:starts_at]) },
      pending_tasks_total: summary[:pending_tasks], of_which_overdue: summary[:overdue_tasks],
      last_customer_message: local(summary.dig(:last_incoming, :at)), last_our_message: local(summary.dig(:last_outgoing, :at)) }
  end

  def activity_line(item)
    return messages_line(item) if item[:kind] == 'messages'

    payload = item[:payload] || {}
    detail = payload['content'] || payload['title'] || [payload['from'], payload['to']].compact.join(' → ')
    [local(item[:at]), item[:event_type], item.dig(:actor, :name), detail.to_s.truncate(160)].compact_blank.join(' · ')
  end

  def messages_line(item)
    last = item[:last] || {}
    who = last[:incoming] ? 'cliente' : 'nosotros'
    "#{item[:day]} · mensajes (#{item.dig(:conversation, :inbox_name)}): #{item[:incoming]} del cliente, " \
      "#{item[:outgoing]} nuestros · último (#{who}): #{last[:content]}"
  end
end
