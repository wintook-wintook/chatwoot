# frozen_string_literal: true

# Motor 2.0 › Seguimiento (2026-12-08): después de 24 h, los seguimientos que escribe el agente con sus palabras (hasta
# MAX_LATER, uno cada template_days) donde sí se puede escribir libre: el chat de la página, Telegram o correo. En
# WhatsApp después de 24 h solo plantilla (Motor2::FollowUp#templates!); en Facebook e Instagram Meta no deja, así que
# ahí termina. Solo si el agente eligió `later` (por ahora, Atención a prospectos).
#   pasos de Motor2::FollowUpJob: LATER_STEP (10), 11, 12; después, END_STEP (cierre sin respuesta)
module Motor2::FollowUpLater
  MAX_LATER = 3
  LATER_STEP = 10
  META_CHANNELS = %w[Channel::FacebookPage Channel::Instagram].freeze

  module_function

  # ¿Le escribe con sus palabras después de 24 h? (no WhatsApp ni Facebook/Instagram, y eligió cuántos)
  def later?(tracking, plan) = plan[:later].to_i.positive? && free_channel?(tracking)

  def free_channel?(tracking) = !Motor2::FollowUp.whatsapp?(tracking) && META_CHANNELS.exclude?(tracking.inbox&.channel_type.to_s)

  # El seguimiento libre `index` (0, 1, 2) a los (index + 1) × template_days días de su último mensaje; después del
  # último, otro plazo igual para contestar y el cierre sin respuesta.
  def later_step(tracking, message, index, plan)
    at = message.created_at + ((index + 1) * days(tracking, plan[:template_days]))
    step = index < plan[:later].to_i ? LATER_STEP + index : Motor2::FollowUp::END_STEP
    Motor2::FollowUpJob.set(wait_until: at).perform_later(tracking.id, message.id, step)
  end

  def later_times(message, plan, tracking)
    return [] unless later?(tracking, plan)

    (1..plan[:later].to_i).map { |n| message.created_at + (n * days(tracking, plan[:template_days])) }
  end

  def days(tracking, count) = Motor2::FollowUp.test_run?(tracking) ? count.minutes : count.days
end
