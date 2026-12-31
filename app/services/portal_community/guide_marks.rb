# Los códigos entre corchetes de las guías de Dali, para quien las lee en el Centro de ayuda. Dentro del sistema Dali los vuelve ligas
# (Assistant::PageLinks); en la página salían tal cual («Bandejas de Entrada ([[inboxes]])», en 80 de 82 guías). Solo cambia lo que se
# enseña: el texto guardado se queda igual, porque Dali lo usa.
#   marks = PortalCommunity::GuideMarks.new(portal)
#   marks.call(texto)              → Markdown: otra guía sale como liga a su artículo; una pantalla, con su nombre del menú
#   marks.call(texto, plain: true) → sin ligas, para las listas y el buscador
# Entre paréntesis, si la pantalla se acaba de nombrar, el código sobra y se quita con todo y paréntesis.
class PortalCommunity::GuideMarks
  MARK = /\[\[([a-z_0-9]+)(?::\d+)?(?:\|([^\]|]+))?\]\]/
  ONLY_MARK = /\A#{MARK}\z/
  ASIDE = / ?\(([^()\n]*\[\[[^()\n]*)\)/
  SAYS_GUIDE = /gu[ií]as?\s+(?:de\s+)?\z/i
  NEAR = 160 # letras antes del paréntesis donde se busca el nombre de la pantalla

  def initialize(portal)
    @portal = portal
  end

  def call(text, plain: false)
    text = text.to_s
    return text unless text.include?('[[')

    text = text.gsub(ASIDE) { aside(Regexp.last_match) }
    text.gsub(MARK) { shown(Regexp.last_match, plain) }
  end

  private

  def aside(match)
    before = "#{match.pre_match.last(NEAR)} #{match[1].gsub(MARK, '')}".downcase
    parts = match[1].split(/(?<=[;,]) /)
    kept = parts.reject { |part| repeated?(part.sub(/[;,]\z/, ''), before) }
    return match[0] if kept.size == parts.size
    return '' if kept.empty?

    "#{' ' if match[0].start_with?(' ')}(#{kept.join(' ').sub(/[;,]\z/, '')})"
  end

  def repeated?(part, before)
    key = part[ONLY_MARK, 1]
    screen = key && Assistant::Pages.label(key)
    screen.present? && before.include?(screen.split(' › ').last.downcase)
  end

  # «agenda» es guía y pantalla: es la guía solo si lo dice.
  def shown(match, plain)
    key = match[1]
    label = Assistant::Pages.label(key)
    guide = guides[key] if label.nil? || match.pre_match.last(20).match?(SAYS_GUIDE)
    return match[2] || label || key.tr('_', ' ').capitalize unless guide

    link(match[2] || guide[:title], guide[:slug], plain)
  end

  def link(title, slug, plain) = plain ? title : "[#{title}](/hc/#{@portal.slug}/articles/#{slug})"

  def guides
    @guides ||= @portal.articles.published.pluck(:title, :slug, :meta)
                       .to_h { |title, slug, meta| [meta.to_h['guide_key'], { title: title, slug: slug }] }
  end
end
