# frozen_string_literal: true

# Asistente (Dali) — preguntas de cómo se usa la plataforma («¿cómo creo un contrato?»,
# «¿para qué sirve el embudo?»). Las respuestas salen de las guías del repo
# (Assistant::Guides), nunca de lo que el modelo crea saber.
#
#   search_guides(query) → las guías que coinciden; si no hay, anota la pregunta
#   read_guide(key)      → el texto de una guía (solo si el usuario tiene su área)
#   report_gap(question) → la guía no traía la respuesta: se anota para escribirla
#
# Lo anotado (AssistantGuideGap) lo revisa el equipo de Kontrolya en el Super Admin.
# Una sola anotación por turno aunque el modelo llame más de una función.
# Se incluye en Assistant::Tools.
module Assistant::GuideTools
  GUIDE_TOOLS = %w[search_guides read_guide report_gap].freeze
  READ_NEXT = 'Ahora read_guide (con su key) de la que encaje y contesta con sus pasos. Si trae `related` y la respuesta ' \
              'no está ahí, read_guide de la que encaje.'

  # Preguntas de cómo se usa la plataforma («¿cómo agendo…?», «¿dónde veo…?», «¿para qué
  # sirve…?», «¿se pueden hacer menciones…?», «¿puedo…?»). Con estas, Assistant::Chat obliga a que la primera vuelta sea search_guides:
  # el modelo chico a veces contestaba de memoria (o copiaba una respuesta vieja) sin buscar.
  # «¿Cómo va el caso?» o «¿cómo está Mario?» no entran (el verbo no es «yo hago»).
  HOW_TO = /
    \b(?:c[oó]mo|d[oó]nde)\s+(?:puedo|podemos|se|le|lo|la|los|las|me|hago|hacemos|\p{L}{2,}o)\b |
    \bd[oó]nde\s+(?:est[aá]n?|queda|quedan|qued[oó]|veo|vemos|encuentro|hay|aparece|aparecen)\b |
    \bpara\s+qu[eé]\s+sirve |
    \b(?:se\s+pued\p{L}*|puedo|podemos|es\s+posible|hay\s+(?:forma|manera|modo|opci[oó]n))\b |
    \bpor\s+qu[eé]\s+no\s+(?:me\s+)?(?:deja|puedo|sale|aparece|veo)
  /xi

  # Subir lo que ya tiene en un Excel o CSV («necesito agregar un inventario que tengo en un excel»): también es de las guías
  # (2026-12-17). «Hoy llevo todo en Excel, arma mi cuenta» no: es del Constructor.
  FILE = /\b(?:excel|csv|xlsx|hoja\s+de\s+c[aá]lculo)\b/i
  FILE_DATA = /inventari|producto|cat[aá]logo|contacto|client|refaccion|unidades|\bautos?\b|lotes|lista\s+de\s+precio/i
  UPLOAD = /\b(?:tengo|traigo|sub[oaei]|subir|import|carg[aou]|cargar|agreg|pas[oae]r?|met[oea]r?|ped[ií])/i

  def self.import_file?(text) = [FILE, FILE_DATA, UPLOAD].all? { |pattern| pattern.match?(text.to_s) }

  # «Algo no funciona» (¿por qué no me deja…?, no sale, me salió un error) ya no es de guías: es soporte (Assistant::SupportTools).
  def self.how_to?(text) = (HOW_TO.match?(text.to_s) || import_file?(text)) && !Assistant::SupportTools.problem?(text)

  # Lo que el usuario escribió en este turno y dónde estaba (lo pone Assistant::Chat). Un turno
  # nuevo olvida las propuestas del anterior (Tools#proposal no repite una en el mismo turno).
  attr_reader :turn

  def turn=(value)
    @proposed = nil
    @turn = value
  end

  # Las guías que se encontraron o leyeron en este turno: Assistant::Chat las guarda en la
  # respuesta para que un «sí» o «ábrela» del siguiente turno sepa cuál era (sin la clave,
  # el modelo pedía read_guide con el título y fallaba).
  def guides_now = @guides_now.to_a.uniq

  # Para Assistant::Chat: la primera vuelta de una pregunta de uso tiene que ser search_guides;
  # las demás, libres.
  def tool_choice
    return 'auto' if @guide_search_forced || !Assistant::GuideTools.how_to?(turn.to_h[:question])

    @guide_search_forced = true
    { type: 'function', function: { name: 'search_guides' } }
  end

  # Buscar y leer la guía gastan 2 vueltas: una pregunta de uso que además pide hacer algo
  # («¿cómo le hago para agendar una llamada con jane?») se quedaba sin vuelta para contestar.
  def guide_rounds = Assistant::GuideTools.how_to?(turn.to_h[:question]) ? 2 : 0

  def tool_search_guides(args)
    results = Assistant::Guides.search(args['query'], @grant)
    (@guides_now ||= []).concat(results.pluck(:key))
    return { guides: results, next: READ_NEXT } if results.any?

    record_gap('no_guide')
    { guides: [], note: 'No hay guía de eso. Dilo así («eso todavía no lo tengo documentado; ya quedó anotado») y no inventes ' \
                        'pantallas ni pasos.' }
  end

  def tool_read_guide(args)
    guide = Assistant::Guides.find(args['key'], @grant)
    return missing_guide(args['key']) unless guide

    @last_guide_key = guide.key
    (@guides_now ||= []) << guide.key
    { key: guide.key, title: guide.title, content: guide.body,
      pages: guide.pages.index_with { |key| Assistant::Pages.label(key) },
      url: Assistant::GuidePublisher.article_url(guide.key),
      community: Assistant::GuideCommunity.for_guide(guide.key) }.compact
  end

  def tool_report_gap(args)
    record_gap('not_covered', question: args['question'], guide_key: args['guide_key'].presence || @last_guide_key)
    { ok: true, note: 'Quedó anotado para documentarlo.' }
  end

  private

  # Sin anotar nada todavía: le damos las que se parecen para que lea la buena.
  def missing_guide(key)
    similar = Assistant::Guides.search(key, @grant)
    { error: 'Esa guía no existe o el usuario no tiene acceso a esa área. Usa la `key` (no el título).',
      guides: similar }.compact_blank
  end

  def record_gap(reason, question: nil, guide_key: nil)
    return if @gap_recorded

    @gap_recorded = true
    AssistantGuideGap.record!(account: @account, user: @user, reason: reason, guide_key: guide_key,
                              question: turn.to_h[:question].presence || question, page: turn.to_h[:page])
  end
end
