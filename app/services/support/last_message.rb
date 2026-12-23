# Agente de soporte (docs/agente_soporte_plan.md F3): cuándo fue el último mensaje recibido o enviado de una bandeja.
#   Support::LastMessage.new(inbox).at(:incoming) → Time | nil (nunca) | :unknown (no se alcanzó a revisar toda)
# Primero sus conversaciones más recientes; si ahí no hay (p. ej. una bandeja de campañas que casi nadie contesta), toda
# la bandeja con un tope de tiempo. Agrupa a propósito: con un MAX(created_at) solo, Postgres recorre todos los mensajes
# de todas las cuentas por fecha hasta hallar uno y, si no hay, se corta a los 14 s.
class Support::LastMessage
  RECENT_CONVERSATIONS = 30
  FULL_TIMEOUT_MS = 2000

  def initialize(inbox)
    @inbox = inbox
  end

  def at(type)
    return if recent_ids.empty?

    recent(type) || (whole_inbox(type) if recent_ids.size == RECENT_CONVERSATIONS)
  end

  private

  def recent_ids
    @recent_ids ||= @inbox.conversations.order(last_activity_at: :desc).limit(RECENT_CONVERSATIONS).pluck(:id)
  end

  # reorder: el orden por defecto de Message no va con GROUP BY.
  def messages(type) = Message.where(account_id: @inbox.account_id, message_type: type).reorder(nil)

  def recent(type)
    messages(type).where(conversation_id: recent_ids).group(:conversation_id).maximum(:created_at).values.max
  end

  def whole_inbox(type)
    Message.transaction(requires_new: true) do
      Message.connection.execute("SET LOCAL statement_timeout = #{FULL_TIMEOUT_MS}")
      messages(type).where(inbox_id: @inbox.id).group(:inbox_id).maximum(:created_at).values.first
    end
  rescue ActiveRecord::QueryCanceled
    :unknown
  end
end
