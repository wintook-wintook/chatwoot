# Centro de ayuda · Comunidad (F5): los artículos de UN portal que mejor contestan una pregunta del chat.
# Usa la misma puntuación que las guías de Dali (Assistant::Guides.score: palabras clave > título > texto, por raíz y
# con las faltas de ortografía comunes). Las soluciones aprobadas de la comunidad del artículo suman como su texto
# (D5); en el portal de Dali, solo si tiene prendido «Dali aprende» (F4).
class PortalCommunity::ArticleSearch
  LIMIT = 4
  SOLUTIONS_PER_ARTICLE = 3

  Hit = Struct.new(:article, :score, :solutions, keyword_init: true)

  def initialize(portal)
    @portal = portal
  end

  # → [Hit] ordenados por puntos (vacío si ninguno llega al mínimo de las guías).
  # prefer: el artículo que el visitante tiene abierto; va primero aunque no sume puntos («¿y esto dónde lo veo?»).
  # exclude: ids de artículos que no se deben usar (los que ya se citaron en respuestas con 👎).
  def search(question, limit: LIMIT, prefer: nil, exclude: [])
    solutions = solutions_by_article
    hits = scored(Assistant::Guides.words_of(question), solutions).reject { |hit| exclude.include?(hit.article.id) }
    preferred = preferred_article(prefer, exclude)
    return hits.first(limit) unless preferred

    own = Hit.new(article: preferred, score: nil, solutions: solutions[preferred.id].to_a)
    [own, *hits.reject { |hit| hit.article.id == preferred.id }].first(limit)
  end

  private

  def preferred_article(prefer, exclude)
    return if prefer.nil? || exclude.include?(prefer.id)

    articles.find_by(id: prefer.id)
  end

  def scored(words, solutions)
    return [] if words.empty?

    hits = articles.map do |article|
      own = solutions[article.id].to_a
      Hit.new(article: article, score: Assistant::Guides.score(guide_for(article, own), words), solutions: own)
    end
    hits.select { |hit| hit.score >= Assistant::Guides::MIN_SCORE }.sort_by { |hit| -hit.score }
  end

  def articles
    @portal.articles.published.select(:id, :title, :slug, :description, :content, :meta, :portal_id)
  end

  def guide_for(article, solutions)
    meta = article.meta.to_h
    keywords = Array(meta['keywords']) + Array(meta['tags'])
    body = [article.description, article.content, *solutions.pluck(:text)].compact.join("\n")
    Assistant::Guides::Guide.new(key: article.id.to_s, title: article.title.to_s, keywords: keywords.map(&:to_s), body: body)
  end

  def use_community?
    @portal.community_enabled?(:comments) && (!@portal.dali_portal? || @portal.community_enabled?(:dali_learns))
  end

  def solutions_by_article
    return {} unless use_community?

    @portal.portal_comments.approved.where(solution: true).order(votes_count: :desc, created_at: :desc).limit(300)
           .group_by(&:article_id)
           .transform_values { |list| list.first(SOLUTIONS_PER_ARTICLE).map { |c| { author: c.public_author, text: c.body } } }
  end
end
