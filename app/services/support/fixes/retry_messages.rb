# A2 (docs/agente_soporte_plan.md §10.2): volver a mandar mensajes que fallaron por algo pasajero (F4): lo mismo que
# «Reintentar» del mensaje. Solo mensajes que el equipo ya escribió (nunca algo nuevo) y que la persona ve.
class Support::Fixes::RetryMessages < Support::Fixes::Base
  MAX = 5

  # Como la revisión de mensajes (F4): en una bandeja donde está (o Administrador) y la conversación la ve.
  def allowed? = messages.any? && messages.all? { |message| in_inbox?(message.inbox_id) && grant.conversation_visible?(message.conversation) }
  def needed? = failed.any?
  def done = 'Listo: los volví a mandar. Si vuelven a fallar, pregúntame otra vez.'

  def preview
    names = failed.filter_map { |message| message.conversation.contact&.name }.uniq.first(3).join(', ')
    text = failed.first.content.to_s.squish.truncate(80)
    { what: "Volver a mandar #{failed.size == 1 ? 'el mensaje' : "#{failed.size} mensajes"} a #{names.presence || 'tu cliente'}: «#{text}»",
      change: 'No salió → Se manda otra vez', reversible: false }
  end

  def apply!
    ids = failed.map(&:id)
    failed.each do |message|
      message.update!(status: :sent, content_attributes: message.content_attributes.to_h.except('external_error'))
      ::SendReplyJob.perform_later(message.id)
    end
    @messages = nil
    { before: { 'message_ids' => ids, 'status' => 'failed' }, after: { 'message_ids' => ids, 'status' => 'sent' } }
  end

  private

  def messages
    @messages ||= Message.where(account_id: account.id, id: Array(params['message_ids']).first(MAX), message_type: :outgoing, private: false)
                         .includes(conversation: :contact).to_a
  end

  def failed = messages.select(&:failed?)
  def in_inbox?(inbox_id) = grant.admin? || InboxMember.exists?(inbox_id: inbox_id, user_id: user.id)
end
