# frozen_string_literal: true

# Un solo dueño del seguimiento por conversación (2026-11-30). El Seguimiento es un agente listo más: al delegarlo en
# una conversación que atiende un agente listo (Prospectos, Clientes, Vendedor de campaña), ese agente se hace a un
# lado (su seguimiento queda en pausa y no contesta: Motor2::ReplyJob) hasta que el Seguimiento termine; entonces
# vuelve a quedar atendiendo y, si el cliente escribe, lo retoma. Los agentes a medida (motor 1.0) no se tocan: con
# uno vivo, el Seguimiento no arranca (AiFollowUps::Creator).
#
#   Motor2::YieldToFollowUp.ready_tracking(conversation) → el seguimiento vivo del agente listo, o nil
#   Motor2::YieldToFollowUp.yield!(tracking, follow_up)  · restore!(follow_up)
module Motor2::YieldToFollowUp
  KEY = 'yielded_to_follow_up'
  LIVE = %w[pending scheduled active paused].freeze

  module_function

  def ready_tracking(conversation)
    return unless conversation

    ContactTracking.joins(:tracking_template).where(conversation_id: conversation.id, status: LIVE)
                   .where(tracking_templates: { engine: Motor2::ENGINE }).order(created_at: :desc).first
  end

  def yield!(tracking, follow_up)
    state = tracking.motor2_state.to_h.merge(KEY => follow_up.id, 'yielded_status' => tracking.status, 'follow_up' => false)
    tracking.update_columns(status: 'paused', motor2_state: state, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # El agente vuelve a atender: solo contesta si el cliente escribe (sin recordatorios pendientes).
  def restore!(follow_up)
    ContactTracking.where("motor2_state ->> '#{KEY}' = ?", follow_up.id.to_s).find_each do |tracking|
      tracking.update_columns(status: 'active', scheduled_for: Motor2::InboxRouter::NO_ATTEMPTS.from_now, # rubocop:disable Rails/SkipsModelValidations
                              motor2_state: tracking.motor2_state.to_h.except(KEY, 'yielded_status'), updated_at: Time.current)
    end
  end
end
