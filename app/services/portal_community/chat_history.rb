# Soporte eficiente · E2 (docs/soporte_eficiente_plan.md §3 bis): las pláticas de UNA persona en el chat de un portal. Todo
# sale de su llave (visitor_key): con el id de la plática de otra persona no se encuentra nada.
#   .current              la que se abre al entrar: la de las últimas 24 h, o nil (se empieza una nueva). Nunca una de un canal
#   .find(id)             una suya, de cualquier día
#   .list(query:, page:)  { chats: [...], more: }, la más reciente primero
# company_ids: las empresas de las que hoy es parte (portal de Dali). Lo contestado de otra no se busca ni se nombra.
class PortalCommunity::ChatHistory
  FRESH = 24.hours
  PER_PAGE = 20
  LAST = Arel.sql('COALESCE(portal_chats.last_message_at, portal_chats.created_at)')
  FOUND = <<~SQL.squish.freeze
    portal_chats.title ILIKE :text OR EXISTS (
      SELECT 1 FROM portal_chat_messages m WHERE m.portal_chat_id = portal_chats.id AND m.content ILIKE :text
      AND (m.role = 'user' OR m.support_account_id IS NULL OR m.support_account_id IN (:companies)))
  SQL

  def initialize(portal:, visitor_key:, company_ids: [])
    @portal = portal
    @visitor_key = visitor_key
    @company_ids = company_ids
  end

  def current = chats.where(conversation_id: nil).where("#{LAST} >= ?", FRESH.ago).order(LAST.desc, id: :desc).first

  # «Nueva conversación» dos veces seguidas no crea dos: se usa la que quedó sin preguntas, con la empresa de la que se viene.
  def unused(company_id)
    chat = current
    chat.tap { chat.update!(support_account_id: company_id) } if chat && chat.last_message_at.nil?
  end

  def find(id) = chats.find_by(id: id.to_i)

  def list(query: nil, page: 1)
    scope = chats.where.not(last_message_at: nil)
    scope = scope.where(FOUND, text: "%#{PortalChat.sanitize_sql_like(query.squish)}%", companies: [0, *@company_ids]) if query.present?
    found = scope.includes(:support_account, conversation: :inbox).order(last_message_at: :desc, id: :desc)
                 .offset(([page.to_i, 1].max - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    { chats: rows(found.first(PER_PAGE)), more: found.size > PER_PAGE }
  end

  private

  def chats = @portal.portal_chats.where(visitor_key: @visitor_key, hidden_at: nil)

  def rows(chats)
    with_case = PortalChatMessage.where(portal_chat_id: chats.map(&:id)).where.not(case_ticket_id: nil).distinct.pluck(:portal_chat_id)
    chats.map do |chat|
      { id: chat.id, title: chat.title, last_message_at: chat.last_message_at.to_i, has_case: with_case.include?(chat.id), channel: chat.channel_name,
        company_name: (chat.support_account&.name if @company_ids.include?(chat.support_account_id)) }
    end
  end
end
