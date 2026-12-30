# Lo que el navegador recibe de los mensajes del chat del portal (PortalChatMessage): con sus fuentes, sus botones, la
# empresa de la que se hablaba y las tarjetas «Arreglar» (F23) sin la ficha ni la empresa, que nunca salen.
# company_ids: sus empresas de hoy (nil en portales de clientes). Lo contestado de una a la que ya no pertenece no se enseña.
class PortalCommunity::ChatMessagesJson
  PRELOAD = [:support_account, :support_investigation, { channel_test: [:user, { inbox: :channel }] }].freeze
  PLAIN = %i[id role author_name content answered rating attempt retry_of_id support choices].freeze

  def initialize(portal, company_ids: nil)
    @portal = portal
    @company_ids = company_ids
  end

  def rows(messages)
    ActiveRecord::Associations::Preloader.new(records: messages, associations: PRELOAD).call
    articles = articles_of(messages)
    messages.map do |message|
      next lost(message) if lost?(message)

      PLAIN.index_with { |key| message.public_send(key) }.merge(
        created_at: message.created_at.to_i, company_id: message.support_account_id, company_name: message.support_account&.name,
        investigating: message.investigating?,
        has_case: message.case_ticket_id.present?,
        channel_test: test_card(message),
        fixes: message.fix_proposals.map { |fix| fix.except('payload', 'account_id') },
        sources: message.article_ids.filter_map { |id| source(articles[id]) }
      )
    end
  end

  private

  def lost?(message)
    @company_ids && message.role == 'assistant' && message.support_account_id && @company_ids.exclude?(message.support_account_id)
  end

  def lost(message)
    { id: message.id, role: message.role, author_name: message.author_name, created_at: message.created_at.to_i, lost: true,
      content: I18n.t('portal_community.chat.support.company_lost'), choices: [], fixes: [], sources: [] }
  end

  def test_card(message) = message.channel_test && PortalCommunity::ChannelTestCard.json(message.channel_test)

  def articles_of(messages)
    ids = messages.flat_map(&:article_ids).uniq
    ids.any? ? @portal.articles.where(id: ids).select(:id, :title, :slug).index_by(&:id) : {}
  end

  def source(article) = article && { title: article.title, url: "/hc/#{@portal.slug}/articles/#{article.slug}" }
end
