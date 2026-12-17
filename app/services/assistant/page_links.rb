# frozen_string_literal: true

# Asistente (Dali) — las pantallas que menciona en su respuesta salen como liga.
# El modelo escribe la clave de Assistant::Pages entre dobles corchetes:
#   [[opportunities]]                     → con el nombre del menú («Ventas › Oportunidades»)
#   [[opportunities|el tablero]]          → con su propio texto
#   [[case:12|OPB-00012]]                 → un registro (revisa que el usuario lo pueda ver)
# y aquí se cambia por [[/app/accounts/1/tickets/commercial/board|Ventas › Oportunidades]],
# que AssistantChat.vue pinta como liga. Si la clave no existe o el registro no se puede
# ver, queda solo el texto (nunca una liga rota).
#
# 2026-12-09: si en lugar de la clave escribe la ruta del menú («Ajustes › Roles», «Catálogos › Ventas › Tipos de cita»,
# con o sin negritas), también sale como liga: se reconoce por la primera y la última parte del nombre de la pantalla
# (lo de en medio puede variar). Lo que ya es liga no se toca.
#
# Uso: Assistant::PageLinks.new(tools).call(content)
class Assistant::PageLinks
  MARKER = /\[\[([a-z_]+)(?::(\d+))?(?:\|([^\]|]{1,80}))?\]\]/

  def initialize(tools)
    @tools = tools
  end

  LINKED = /(\[\[[^\]]*\]\])/

  # Por pantalla: «Primera › (lo que sea ›) Última», con o sin ** alrededor; las de nombre más largo primero.
  def self.patterns
    @patterns ||= begin
      list = Assistant::Pages::SCREENS.filter_map { |key, page| pattern_for(key, page['label'].to_s.split(' › ')) }
      list.sort_by { |_, pattern| -pattern.source.length }
    end
  end

  def self.pattern_for(key, parts)
    return nil if parts.size < 2

    middle = '(?: › [^›\n*\[\]|]{1,40}?)*'
    [key, /\*{0,2}(#{Regexp.escape(parts.first)}#{middle} › #{Regexp.escape(parts.last)})(?![\p{L}\p{N}])\*{0,2}/i]
  end

  def call(content)
    return content if content.blank?

    menu_paths(markers(without_made_up_urls(content)).gsub(MENU_IN_BRACKETS, '\\1'))
  end

  # «[[Ventas › Inventario de unidades]]»: puso el nombre del menú en vez de la clave (2026-12-17: salía con los corchetes).
  MENU_IN_BRACKETS = %r{\[\[([^\]|/]+ › [^\]|/]+)\]\]}

  WEB_LINK = %r{\[([^\]]{1,120})\]\((https?://[^)\s]+)\)}

  # Una liga web inventada (p. ej. «kontrolya.com/guia/…») queda solo como texto; las de la plataforma y del Centro de
  # ayuda (/hc/, la `url` de las guías publicadas) se respetan.
  def without_made_up_urls(content)
    base = ENV.fetch('FRONTEND_URL', '').to_s
    content.gsub(WEB_LINK) do
      text = Regexp.last_match(1)
      url = Regexp.last_match(2)
      (base.present? && url.start_with?(base)) || url.include?('/hc/') ? Regexp.last_match(0) : text
    end
  end

  private

  def markers(content)
    content.gsub(MARKER) do
      key = Regexp.last_match(1)
      id = Regexp.last_match(2)&.to_i
      label = Regexp.last_match(3).presence&.strip || Assistant::Pages.label(key)
      path = @tools.page_path(key, id)
      if path && label.present?
        "[[#{path}|#{label}]]"
      else
        label.to_s
      end
    end
  end

  # Las rutas del menú escritas a mano → liga (fuera de lo que ya es liga).
  def menu_paths(content)
    content.split(LINKED).map { |part| part.match?(LINKED) ? part : link_paths(part) }.join
  end

  # «**Ajustes** > **Bandejas**» o «Ajustes > Bandejas» → «Ajustes › Bandejas» (así lo reconoce link_paths).
  SPLIT_BOLD = /\*\*([^*\n]{1,40})\*\*\s*(?:>|»|›)\s*\*\*([^*\n]{1,40})\*\*/
  ARROW = /(\p{L}) (?:>|») (\p{Lu})/

  def joined_paths(text)
    text = text.gsub(SPLIT_BOLD, '**\\1 › \\2**') while text.match?(SPLIT_BOLD)
    text.gsub(ARROW, '\\1 › \\2')
  end

  def link_paths(text)
    self.class.patterns.reduce(joined_paths(text)) do |current, (key, pattern)|
      current.gsub(pattern) do
        written = Regexp.last_match(1)
        path = @tools.page_path(key, nil)
        path ? "[[#{path}|#{written}]]" : Regexp.last_match(0)
      end
    end
  end
end
