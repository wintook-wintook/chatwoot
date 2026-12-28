# frozen_string_literal: true

# «Atención a prospectos» — se le pidieron sus datos antes de pasarlo a un asesor (Motor2::Skills::QualifyPass) y ya no
# contestó: se pasa igual, sin escribirle nada. Si contestó, su turno ya lo pasó y aquí no se hace nada.
class Motor2::ContactPassJob < ApplicationJob
  queue_as :default

  WAIT = 15.minutes

  def perform(tracking_id, message_id)
    tracking = ContactTracking.find_by(id: tracking_id)
    return unless tracking&.conversation

    tracking.with_lock { pass(tracking) if waiting?(tracking, message_id) }
  end

  private

  def waiting?(tracking, message_id)
    conversation = tracking.conversation
    Motor2::LIVE.include?(tracking.status) && tracking.motor2_state.to_h['pass_pending'].present? && !conversation.resolved? &&
      !conversation.messages.incoming.exists?(['id > ?', message_id]) && !Motor2::FollowUp.person_wrote_after?(conversation, message_id)
  end

  def pass(tracking)
    config = Motor2::Config.for(tracking)
    state = tracking.motor2_state.to_h
    kind, reason = state.delete('pass_pending').values_at('kind', 'reason')
    state['qualified'] = true if kind == 'qualified'
    state['passed'] = true if Motor2::Skills::QualifyPass.keeps?(config.function, kind)
    tracking.update_columns(motor2_state: state, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    Motor2::Outcomes.new(tracking, tracking.conversation, config).apply(kind, "#{reason} (se le pidieron sus datos y no contestó)")
    Motor2::FollowUp.cancel!(tracking) if state['passed']
  end
end
