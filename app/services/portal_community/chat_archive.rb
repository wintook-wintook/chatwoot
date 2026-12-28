# Soporte eficiente · E3 (docs/soporte_eficiente_plan.md §3 bis): las pláticas del chat de un portal, para el equipo que lo
# modera (solo lectura). También las que la persona quitó de su lista (D14).
#   .list(filters, page:)  { chats: [...], total: }, la más reciente primero
#        q: persona, correo, empresa o texto · result: case | unanswered | down | up · from / to: segundos (epoch)
#   .find(id)              una de este portal
#   .messages(chat)        con sus artículos, su caso y la revisión de donde salió
class PortalCommunity::ChatArchive
  PER_PAGE = 25
  MESSAGES = 500
  FINDINGS = 6
  IN_MESSAGES = 'EXISTS (SELECT 1 FROM portal_chat_messages m WHERE m.portal_chat_id = portal_chats.id AND %s)'.freeze
  RESULTS = {
    'unanswered' => format(IN_MESSAGES, "m.role = 'assistant' AND m.answered = FALSE"),
    'down' => format(IN_MESSAGES, "m.rating = 'down'"),
    'up' => format(IN_MESSAGES, "m.rating = 'up'")
  }.freeze
  FOUND = <<~SQL.squish.freeze
    portal_chats.author_name ILIKE :text OR portal_chats.author_email ILIKE :text OR portal_chats.title ILIKE :text OR EXISTS (
      SELECT 1 FROM portal_chat_messages m LEFT JOIN accounts a ON a.id = m.support_account_id
      WHERE m.portal_chat_id = portal_chats.id AND (m.content ILIKE :text OR a.name ILIKE :text))
  SQL

  def initialize(portal)
    @portal = portal
  end

  def find(id) = @portal.portal_chats.find(id)

  def list(filters, page: 1)
    scope = filtered(@portal.portal_chats.where.not(last_message_at: nil), filters)
    chats = scope.order(last_message_at: :desc, id: :desc).offset(([page.to_i, 1].max - 1) * PER_PAGE)
                 .limit(PER_PAGE).includes(conversation: :inbox).to_a
    { chats: rows(chats), total: scope.count }
  end

  def row(chat) = rows([chat]).first

  def messages(chat)
    list = chat.messages.includes(:support_account, :case_ticket, :support_session).last(MESSAGES)
    articles = @portal.articles.includes(:category).where(id: list.flat_map(&:article_ids).uniq).index_by(&:id)
    shown = []
    list.map do |message|
      session = message.support_session unless shown.include?(message.support_session_id)
      shown << message.support_session_id
      message_json(message).merge(session: session && session_json(session),
                                  articles: message.article_ids.filter_map { |id| article_json(articles[id]) })
    end
  end

  private

  def filtered(scope, filters)
    text = filters[:q].to_s.squish
    scope = scope.where(FOUND, text: "%#{PortalChat.sanitize_sql_like(text)}%") if text.present?
    scope = by_result(scope, filters[:result])
    scope = scope.where(last_message_at: Time.zone.at(filters[:from].to_i)..) if filters[:from].present?
    scope = scope.where(last_message_at: ...Time.zone.at(filters[:to].to_i)) if filters[:to].present?
    scope
  end

  def by_result(scope, result)
    return scope.with_case if result == 'case'

    RESULTS.key?(result) ? scope.where(RESULTS[result]) : scope
  end

  def rows(chats)
    companies = companies_of(chats)
    results = results_of(chats)
    chats.map do |chat|
      { id: chat.id, title: chat.title, author_name: chat.author_name, author_email: chat.author_email,
        last_message_at: chat.last_message_at.to_i, questions_count: chat.questions_count, companies: companies[chat.id].to_a.map(&:last).sort,
        results: results.filter_map { |key, ids| key if ids.include?(chat.id) }, **origin(chat) }
    end
  end

  # Por dónde llegó: vacío si fue en el Centro de ayuda.
  def origin(chat) = { channel: chat.channel_name, conversation_id: chat.conversation&.display_id }

  def companies_of(chats)
    PortalChatMessage.where(portal_chat_id: chats.map(&:id)).joins(:support_account).distinct.pluck(:portal_chat_id, 'accounts.name')
                     .group_by(&:first)
  end

  def results_of(chats)
    scope = PortalChat.where(id: chats.map(&:id))
    { 'case' => scope.with_case.ids }.merge(RESULTS.transform_values { |sql| scope.where(sql).ids })
  end

  def message_json(message)
    { id: message.id, role: message.role, author_name: message.author_name, content: message.content, answered: message.answered,
      rating: message.rating, reason: message.reason, created_at: message.created_at.to_i,
      company_name: message.support_account&.name, case_ticket: case_json(message.case_ticket) }
  end

  def session_json(session)
    findings = session.problem_findings.first(FINDINGS).map { |finding| finding.values_at('title', 'detail').compact_blank.join(' · ') }
    { id: session.id, status: session.status, problem: session.problem, findings: findings, case_ticket: case_json(session.case_ticket) }
  end

  # Solo los casos de la cuenta del portal: es a la que se puede entrar desde aquí.
  def case_json(ticket)
    { id: ticket.id, folio: ticket.folio.presence || "##{ticket.id}" } if ticket && ticket.account_id == @portal.account_id
  end

  def article_json(article)
    { id: article.id, title: article.title, locale: article.category&.locale || @portal.default_locale } if article
  end
end
