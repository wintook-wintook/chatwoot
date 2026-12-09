# frozen_string_literal: true

# Motor 2.0 — al entregarle la conversación a una persona: el responsable y el equipo del destino. Si el destino es solo
# un equipo y la conversación no tiene responsable (las de campaña nacen sin él: Plan-Agente-IA-en-Conversaciones), queda
# el dueño de la campaña; y se quita la marca «ai_campaign» para que la asignación automática vuelva a funcionar.
# handoff_at (2026-12-08): desde la entrega cuenta como «esperando a una persona» hasta que una conteste.
module Motor2::HandoffAssign
  module_function

  def call(conversation, target, tracking: nil)
    attrs = { assignee_id: assignee_for(conversation, target, tracking), team_id: team_for(conversation, target) }
    # handoff_at: desde aquí el cliente espera a una persona (Reports::AttentionRules, escalamiento).
    attrs[:additional_attributes] = conversation.additional_attributes.to_h.except('ai_campaign')
                                                .merge('handoff_at' => Time.current.utc.iso8601)
    conversation.update!(attrs.compact)
  end

  # Solo la marca de entrega (2026-12-09): la ponen TODAS las entregas a una persona (Motor2::AttendClock en los cuatro
  # agentes listos y el Seguimiento IA al pedir una persona). Sin ella, el «te paso con un asesor» de la IA cuenta como
  # respuesta y el escalamiento de la bandeja no ve que el cliente sigue esperando.
  def waiting!(conversation)
    return unless conversation

    conversation.update!(additional_attributes: conversation.additional_attributes.to_h.merge('handoff_at' => Time.current.utc.iso8601))
  end

  def assignee_for(conversation, target, tracking)
    user = conversation.account.users.where(id: target[:user_id]).pick(:id) if target[:user_id].present?
    user || (tracking&.tracking_campaign&.user_id if conversation.assignee_id.blank?)
  end

  def team_for(conversation, target)
    target[:team_id].present? ? conversation.account.teams.where(id: target[:team_id]).pick(:id) : nil
  end
end
