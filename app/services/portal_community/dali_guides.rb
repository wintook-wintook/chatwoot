# Preguntas sobre mi cuenta (docs/preguntas_de_mi_cuenta_plan.md F1a/F1d): la herramienta buscar_guias de
# PortalCommunity::DaliAnswer y las ligas de su respuesta.
#   search(texto)      → los artículos del portal para el modelo (id, título, texto, soluciones de usuarios)
#   with_links(texto)  → F1d: el modelo inventaba el dominio (https://hc/…, https://ayuda-dali/…). Marca [guía: ID] y
#                        aquí se pone «Más detalle en el artículo: [título](/hc/…)», como ChatAnswer; una liga a una de
#                        las guías que trajo, con el dominio que sea, queda con la suya. Una marca a media oración
#                        («consulta la guía [guía: 458].») se vuelve la liga ahí mismo
#   with_access_notice(texto) → si el rol no entra a lo que explica la guía citada, lo avisa al final (GuideAccess)
#   cited(texto)       → las guías cuya liga quedó en la respuesta (fuentes del mensaje)
class PortalCommunity::DaliGuides
  CHARS = 6_000 # por guía; de una más larga van las secciones de lo que se pregunta (PortalCommunity::GuideFit)
  # También «[aquí: guía 82]» (23/12/2026: el modelo la escribió así); no una liga «[Guía 3](…)».
  MARK = /\[(?:[^\[\]]*\s)?gu[ií]a\s*:?\s*#?(\d+)\s*\](?!\()/i
  LOOSE_MARK = /\[[^\[\]]*:\s*#?(\d+)\s*\](?!\()/ # «[aquí: 82]»: solo si 82 es una de las guías que trajo
  MD_LINK = /\[([^\]]+)\]\(([^)\s]+)\)/

  # Las empresas (AccountUser) con cuyo rol se avisa; las pone DaliAnswer en cuanto sabe de cuál se habla.
  attr_writer :members

  def initialize(portal, article = nil)
    @portal = portal
    @article = article
    @hits = {}
  end

  def search(text)
    hits = PortalCommunity::ArticleSearch.new(@portal).search(text.to_s, prefer: @article)
    return { articulos: [], nota: 'Ninguna guía coincide.' } if hits.empty?

    { articulos: hits.map { |hit| json(hit, text.to_s) } }
  end

  def with_links(content)
    content = inline_marks(fix_links(plain_marks(content.to_s)))
    marked = content.scan(MARK).flatten.map(&:to_i).uniq.filter_map { |id| @hits[id] }
    content = content.gsub(MARK, '').rstrip
    main = marked.find { |article| content.exclude?(url(article)) }
    return content unless main && marked.none? { |article| content.include?(url(article)) }

    "#{content}\n\n#{I18n.t('portal_community.chat.read_more', link: "[#{main.title}](#{url(main)})")}"
  end

  def with_access_notice(content)
    articles = @hits.values_at(*cited(content)).sort_by { |article| content.index(url(article)) }
    notice = access.notice(articles)
    notice.nil? || content.include?(notice) ? content : "#{content}\n\n#{notice}"
  end

  def cited(content) = @hits.values.select { |article| content.to_s.include?(url(article)) }.map(&:id)

  def url(article) = "/hc/#{@portal.slug}/articles/#{article.slug}"

  private

  # «quien_puede» solo si entra a esa área: si no, el aviso del sistema ya lo dice y el modelo lo repetía.
  def permissions(article)
    status = access.status(article)
    { acceso: status, quien_puede: (PortalCommunity::GuideAccess.who(article.content) if status == :full) }.compact
  end

  def access = (@access ||= PortalCommunity::GuideAccess.new(@members))

  def plain_marks(content)
    content.gsub(LOOSE_MARK) { |mark| @hits.key?(Regexp.last_match(1).to_i) ? "[guía: #{Regexp.last_match(1)}]" : mark }
  end

  # La marca con texto después (no solo al final) queda como la liga en esa posición.
  def inline_marks(content)
    content.gsub(MARK) do
      match = Regexp.last_match
      article = @hits[match[1].to_i]
      next match[0] if article.nil? || match.post_match.strip.empty?

      "[#{article.title}](#{url(article)})"
    end
  end

  def fix_links(content)
    content.gsub(MD_LINK) do
      text = Regexp.last_match(1)
      href = Regexp.last_match(2)
      article = @hits.values.find { |hit| href.end_with?("/articles/#{hit.slug}") }
      article ? "[#{text}](#{url(article)})" : Regexp.last_match(0)
    end
  end

  def json(hit, text)
    @hits[hit.article.id] = hit.article
    { id: hit.article.id, titulo: hit.article.title, abierto: hit.article.id == @article&.id,
      texto: PortalCommunity::GuideFit.call(hit.article.content, text, CHARS),
      **permissions(hit.article),
      soluciones_de_usuarios: hit.solutions.map { |solution| "#{solution[:author]}: #{solution[:text]}" } }
  end
end
