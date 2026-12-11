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
# - Desatendida (2026-12-08): el cliente escribió y nadie le contestó después. Cuenta como respuesta cualquier mensaje
#   público que le mandamos: una persona, un agente de IA o bot, o desde el teléfono. No cuentan las notas privadas, las
#   respuestas automáticas de una automatización ni los mensajes de campaña. Antes se tomaba de first_reply_created_at /
#   waiting_since, que se quedaban puestas (p. ej. si antes salió un mensaje de automatización o de bot).
# - Entrega de la IA a una persona (2026-12-08): conversations.additional_attributes['handoff_at'] (Motor2::HandoffAssign).
#   Desde ese momento el cliente espera a una PERSONA: «te paso con un asesor» no lo atiende. Queda desatendida desde la
#   entrega hasta que conteste alguien que no sea IA.
module Reports::AttentionRules
  AI_NAMES = { 'first_response' => 'ai_first_response', 'reply_time' => 'ai_reply_time' }.freeze
  RESPONSE_NAMES = %w[first_response reply_time].freeze
  # Un mensaje `rm` que cuenta como respuesta al cliente (message_type 1 = outgoing): público, sin automatización ni campaña.
  REPLY_SQL = <<~SQL.squish.freeze
    rm.conversation_id = conversations.id AND rm.message_type = 1 AND rm.private = FALSE
    AND COALESCE(rm.content_attributes::text, '') NOT LIKE '%automation_rule_id%'
    AND (rm.additional_attributes ->> 'campaign_id') IS NULL
  SQL
  # Una respuesta de una persona: además, no de un agente de IA (ai_message? en SQL; content_attributes es texto JSON).
  HUMAN_REPLY_SQL = <<~SQL.squish.freeze
    #{REPLY_SQL} AND COALESCE(rm.content_attributes::text, '') NOT LIKE '%ai_agent%'
    AND COALESCE(rm.content_attributes::text, '') NOT LIKE '%sentiment_auto_reply%'
    AND COALESCE(rm.content_attributes::text, '') NOT LIKE '%ai_follow_up_id%'
  SQL
  HANDOFF_AT_SQL = "NULLIF(conversations.additional_attributes ->> 'handoff_at', '')::timestamp"
  # La IA la entregó a una persona y ninguna persona ha contestado desde entonces.
  HANDOFF_PENDING_SQL = <<~SQL.squish.freeze
    (#{HANDOFF_AT_SQL} IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM messages rm WHERE #{HUMAN_REPLY_SQL} AND rm.created_at >= #{HANDOFF_AT_SQL}))
  SQL
  # Conversation.unattended: algún mensaje del cliente (message_type 0 = incoming) sin una respuesta después, o la IA la
  # entregó y ninguna persona ha contestado.
  AWAITING_REPLY_SQL = <<~SQL.squish.freeze
    (EXISTS (SELECT 1 FROM messages cm WHERE cm.conversation_id = conversations.id AND cm.message_type = 0
      AND NOT EXISTS (SELECT 1 FROM messages rm WHERE #{REPLY_SQL} AND rm.created_at >= cm.created_at))
     OR #{HANDOFF_PENDING_SQL})
  SQL
  # Desde cuándo espera: su primer mensaje después de la última respuesta, o la entrega a una persona (lo que sea antes).
  WAITING_FROM_SQL = <<~SQL.squish.freeze
    LEAST((SELECT MIN(cm.created_at) FROM messages cm WHERE cm.conversation_id = conversations.id AND cm.message_type = 0
      AND cm.created_at > COALESCE((SELECT MAX(rm.created_at) FROM messages rm WHERE #{REPLY_SQL}), '-infinity')),
      CASE WHEN #{HANDOFF_PENDING_SQL} THEN #{HANDOFF_AT_SQL} END)
  SQL
  # ¿Alguna vez le contestamos?
  EVER_REPLIED_SQL = "EXISTS (SELECT 1 FROM messages rm WHERE #{REPLY_SQL})".freeze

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
