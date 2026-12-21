# Centro de ayuda · Comunidad: lo común de los controladores públicos de un artículo (F1 y F3).
module PortalCommunityContext
  extend ActiveSupport::Concern

  included do
    before_action :portal
    before_action :ensure_comments_enabled
    before_action :set_article
    before_action :set_visitor
  end

  private

  def ensure_comments_enabled
    head :not_found unless portal.community_enabled?(:comments)
  end

  def set_article
    @article = @portal.articles.published.find_by(slug: params[:article_slug])
    head :not_found if @article.nil?
  end

  def set_visitor
    @visitor = PortalCommunity::Visitor.from_request(@portal, cookies)
  end

  def voter_key(create: false)
    PortalCommunity::Visitor.voter_key(@visitor, cookies, create: create)
  end
end
