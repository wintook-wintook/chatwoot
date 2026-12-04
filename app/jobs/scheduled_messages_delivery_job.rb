# frozen_string_literal: true

# Mensajes programados — cada minuto entrega los vencidos de los últimos 3 días.
#
# 2026-12-04 (antes de subir a productivo): cada mensaje se **aparta** antes de mandarlo (UPDATE … WHERE sent =
# false). Si dos corridas se enciman (cola atrasada), solo la que lo apartó lo manda: el cliente nunca recibe el
# mismo mensaje dos veces. Si la entrega falla, se suelta para reintentarlo en la siguiente corrida.
class ScheduledMessagesDeliveryJob < ApplicationJob
  queue_as :low

  WINDOW = 3.days

  def perform
    ScheduledMessage.where(sent: false, scheduled_at: WINDOW.ago..Time.current)
                    .includes(:conversation, :user, :account)
                    .find_each(batch_size: 100) { |scheduled_message| deliver_one(scheduled_message) }
  end

  private

  def deliver_one(scheduled_message)
    return unless valid_for_delivery?(scheduled_message)
    return unless claim(scheduled_message)

    release(scheduled_message) unless scheduled_message.deliver!
  rescue StandardError => e
    release(scheduled_message)
    Rails.logger.error("[ScheduledMessages] ID #{scheduled_message.id}: #{e.class}: #{e.message}")
  end

  # true solo para la corrida que lo apartó.
  def claim(scheduled_message)
    ScheduledMessage.where(id: scheduled_message.id, sent: false).update_all(sent: true) == 1 # rubocop:disable Rails/SkipsModelValidations
  end

  def release(scheduled_message)
    ScheduledMessage.where(id: scheduled_message.id, sent_at: nil).update_all(sent: false) # rubocop:disable Rails/SkipsModelValidations
  end

  def valid_for_delivery?(scheduled_message)
    missing = %i[conversation user account].find { |assoc| scheduled_message.public_send(assoc).blank? }
    return log_invalid(scheduled_message, "sin #{missing}") if missing
    return true unless scheduled_message.is_template?
    return log_invalid(scheduled_message, 'plantilla incompleta') unless complete_template?(scheduled_message)
    return log_invalid(scheduled_message, 'la bandeja no soporta plantillas') unless supports_templates?(scheduled_message.conversation.inbox)

    true
  end

  def complete_template?(scheduled_message)
    scheduled_message.template_name.present? && scheduled_message.template_language.present? &&
      scheduled_message.template_category.present?
  end

  # Canal de WhatsApp Business.
  def supports_templates?(inbox)
    return false unless inbox

    inbox.channel_type == 'Channel::Whatsapp' || inbox.additional_attributes&.dig('provider_config', 'api_key').present?
  end

  def log_invalid(scheduled_message, why)
    Rails.logger.warn("[ScheduledMessages] ID #{scheduled_message.id} no se entrega: #{why}")
    false
  end
end
