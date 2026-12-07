# frozen_string_literal: true

# Informes de conversaciones (2026-12-07): las reglas con que se miden los tiempos de atención, las mismas al
# registrar cada evento (ReportingEventListener) y al recalcular el histórico (Reports::RebuildEvents):
#
# - Primera respuesta: desde el primer mensaje del cliente, no desde que se creó la conversación. Si la conversación
#   la empezamos nosotros (campaña, aviso, reporte), no hay «primera respuesta»: cuando el cliente conteste, lo que
#   tardemos en responderle cuenta como tiempo de respuesta.
# - Lo que contesta un agente de IA se guarda aparte (ai_first_response / ai_reply_time, sin usuario): no se le acredita
#   a la persona con cuyo usuario se guarda el mensaje.
# - Resolución: desde que el cliente volvió a escribir después de la resolución anterior, no desde que se creó.
# - El chat interno del equipo no es atención a clientes: no se mide.
module Reports::AttentionRules
  AI_NAMES = { 'first_response' => 'ai_first_response', 'reply_time' => 'ai_reply_time' }.freeze
  RESPONSE_NAMES = %w[first_response reply_time].freeze

  module_function

  # Mensaje de un agente de IA (agentes 2.0, Seguimiento IA, agentes a medida): se guardan con un usuario de la cuenta.
  def ai_message?(message)
    attrs = message.content_attributes.to_h.with_indifferent_access
    attrs[:ai_agent].present? || attrs[:sentiment_auto_reply].present? || attrs[:ai_follow_up_id].present?
  end

  def internal?(conversation)
    conversation&.inbox&.channel_type == 'Channel::Internal'
  end

  def internal_inbox_ids(account)
    InternalChannel::Access.internal_inbox_ids(account)
  end

  # El primer mensaje del cliente en (after, before]; nil si no escribió (la conversación la empezamos nosotros).
  def customer_start(conversation, after:, before:)
    scope = conversation.messages.unscope(:order).where(message_type: :incoming, private: false).where(created_at: ..before)
    scope = scope.where('messages.created_at > ?', after) if after
    scope.minimum(:created_at)
  end

  # Desde cuándo contar la resolución: el primer mensaje del cliente después de la resolución anterior; si no escribió,
  # la resolución anterior (la reabrimos nosotros); la primera vez, cuando se creó.
  def resolution_start(conversation, resolved_at)
    previous = ReportingEvent.where(conversation_id: conversation.id, name: 'conversation_resolved')
                             .where(event_end_time: ...resolved_at).maximum(:event_end_time)
    return conversation.created_at unless previous

    customer_start(conversation, after: previous, before: resolved_at) || previous
  end
end
