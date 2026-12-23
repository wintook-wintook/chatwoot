# Lo que el navegador recibe de los mensajes del chat del portal (PortalChatMessage): con sus fuentes, sus botones, la
# empresa de la que se hablaba y las tarjetas «Arreglar» (F23) sin la ficha ni la empresa, que nunca salen.
class PortalCommunity::ChatMessagesJson
  PLAIN = %i[id role author_name content answered rating attempt retry_of_id support choices].freeze

  def initialize(portal)
    @portal = portal
  end

  def rows(messages)
    ActiveRecord::Associations::Preloader.new(records: messages, associations: :support_account).call
    articles = articles_of(messages)
    messages.map do |message|
      PLAIN.index_with { |key| message.public_send(key) }.merge(
        created_at: message.created_at.to_i, company_id: message.support_account_id, company_name: message.support_account&.name,
        has_case: message.case_ticket_id.present?,
        fixes: message.fix_proposals.map { |fix| fix.except('payload', 'account_id') },
        sources: message.article_ids.filter_map { |id| source(articles[id]) }
      )
    end
  end

  private

  def articles_of(messages)
    ids = messages.flat_map(&:article_ids).uniq
    ids.any? ? @portal.articles.where(id: ids).select(:id, :title, :slug).index_by(&:id) : {}
  end

  def source(article) = article && { title: article.title, url: "/hc/#{@portal.slug}/articles/#{article.slug}" }
end
