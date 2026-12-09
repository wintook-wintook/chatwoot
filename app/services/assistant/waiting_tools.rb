# frozen_string_literal: true

# Asistente (Dali) — waiting_conversations(person, days) (2026-12-08), al momento y sin IA:
#   - quién espera respuesta ahora: «Sin atender ahora» de Análisis de conversaciones (Reports::UnattendedList);
#   - lo que se escaló o se avisó (escalamiento por bandeja: ReportingEvent conversation_escalated).
# Quien ve Mi negocio, de todos o de una persona; los demás, solo lo suyo. Usa analysis_person / attention_refusal de
# Assistant::AnalysisTools.
module Assistant::WaitingTools
  WAITING_NOTE = 'waiting.groups: day (más de 1 día), hour (más de 1 hora), five (más de 5 min), new (recién llegadas); ' \
                 'never = nunca le han contestado; level 1 = se avisó, 2 = escalada. Cita los #número. escalated: lo que se ' \
                 'escaló (level 2) o se avisó (1) desde since, con a quién le tocaba (owner). Si no hay nada, dilo en positivo.'
  ESCALATED_LIMIT = 50

  def tool_waiting_conversations(args)
    manager = Cases::Ai::ReviewAccess.new(@account, @user).manager?
    name = args['person'].to_s.strip
    person = name.present? ? analysis_person(name) : nil
    refusal = attention_refusal(name, person, manager)
    return { available: false, hint: refusal } if refusal

    person = @user unless manager
    since = @zone.today.beginning_of_day - ([args['days'].to_i, 1].max - 1).days
    escalated = escalated_since(since, person)
    { waiting: Reports::UnattendedList.new(@account, assignee_id: person&.id).call,
      escalated: escalated, since: since.to_date.iso8601, escalated_note: (NONE_ESCALATED if escalated.empty?),
      page: 'Informes › Conversaciones › Análisis de conversaciones («Sin atender ahora»)', note: WAITING_NOTE }.compact
  end

  # 2026-12-09: sin esto, Dali contaba como «escalada» a quien solo está esperando.
  NONE_ESCALATED = 'NADA se escaló ni se avisó en esos días (escalated vacío): dilo así. Lo de waiting es quién espera ' \
                   'respuesta, NO lo escalado; si te preguntó por lo escalado, menciónalo aparte como «además, esperan…».'

  private

  def escalated_since(since, person)
    events = ReportingEvent.where(account_id: @account.id, name: 'conversation_escalated', created_at: since..)
    events = events.where(user_id: person.id) if person
    conversations = Conversation.where(id: events.select(:conversation_id)).includes(:contact).index_by(&:id)
    owners = User.where(id: events.select(:user_id)).index_by(&:id)
    events.order(created_at: :desc).limit(ESCALATED_LIMIT).map do |event|
      escalated_row(event, conversations[event.conversation_id], owners[event.user_id])
    end
  end

  def escalated_row(event, conversation, owner)
    { id: conversation&.display_id, contact: conversation&.contact&.name, level: event.value.to_i,
      owner: owner&.available_name, at: event.created_at.in_time_zone(@zone).strftime('%d/%m %H:%M') }
  end
end
