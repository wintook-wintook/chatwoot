# frozen_string_literal: true

# Motor 2.0 — las opciones que se le dan al cliente, por páginas (2026-12-24). Lo comparten el Inventario de unidades
# (Motor2::Skills::Units) y el Catálogo de productos y servicios (Motor2::Skills::Recommend): sirve para cualquier giro.
#   - solo cuenta como dado lo que de verdad salió en el mensaje. Antes contaba lo que trajo la búsqueda: si el modelo
#     escribía 8 de 20, o una revisión cambiaba la respuesta, las demás ya no se le ofrecían nunca;
#   - una lista de más de LONG opciones la escribe el código donde el modelo pone MARK: completa y con sus precios tal cual;
#   - si quedan más, lo dice el código con el número exacto («Tengo otras 7 opciones, ¿quieres verlas?»).
#
# La habilidad abre la página con open_page y dice en given(ids) qué guardar; lo demás lo hace polish.
#   opciones: [{ id:, title:, line: }]
module Motor2::Skills::OfferList
  MARK = '[LISTA]'
  LONG = 5
  MAX_COUNT = 20
  Page = Struct.new(:options, :left, :list, keyword_init: true)

  LIST_NOTE = "Escribe solo una frase corta de entrada y, en otro renglón, #{MARK}: ahí el sistema pone las opciones completas con " \
              'sus precios. No las escribas tú.'.freeze
  LEFT_NOTE = 'Si quedan más, NO digas cuántas: lo agrega el sistema.'

  # El mensaje ya revisado: se completa la lista, se anota lo que sí se le dio y se dice cuántas faltan.
  def polish(reply)
    page = @page
    return reply.to_s.gsub(MARK, '').strip if page.nil?

    @page = nil
    text, ids = written(reply.to_s, page)
    given(ids)
    left = page.left.to_i - ids.size
    ids.empty? || page.left.nil? || left < 1 ? text : with_left(text, left)
  end

  private

  # left: cuántas quedaban por dar, contando las de esta página (nil: no se dice).
  def open_page(options, left:, list:)
    @page = Page.new(options: options, left: left, list: list)
  end

  def written(text, page)
    return [text, Motor2::Skills::OfferedTitles.in(text, page.options)] unless text.include?(MARK)

    # Si además escribió alguna, no sale dos veces.
    own = text.lines.select { |line| line.exclude?(MARK) && Motor2::Skills::OfferedTitles.in(line, page.options).any? && line.exclude?('¿') }
    list = "\n#{page.options.map { |o| "• #{o[:line]}" }.join("\n")}\n"
    out = (text.lines - own).join.sub(MARK) { list }.gsub(MARK, '').gsub(/\n{3,}/, "\n\n").strip
    [out, page.options.pluck(:id)]
  end

  LAST_QUESTION = /\s*¿[^¿]*\?[\s\p{Emoji_Presentation}]*\z/

  # Una sola pregunta por mensaje: si le toca una de la empresa (calificar, cotizar), esa se queda y lo que falta va antes;
  # si no, la pregunta es si quiere ver más.
  def with_left(text, left)
    # Al despedirse no; si lo pasó a un asesor y sigue contestando (Motor2::Skills::QualifyPass), sí.
    return text if @turn.decision && !Motor2::Skills::QualifyPass.keeps?(config.function, @turn.decision.first)

    more = left == 1 ? 'Tengo otra opción' : "Tengo otras #{left} opciones"
    question = text[LAST_QUESTION].to_s.strip
    return before_question(text, "#{more} por si quieres ver más.", question) if question.present? && company_question?(question)

    [without_own_questions(text), "#{more}, ¿quieres #{left == 1 ? 'verla' : 'verlas'}?"].join("\n\n")
  end

  # Lo que falta va antes de la pregunta de la empresa y de la frase que la conecta («Para avanzar, solo me falta…»).
  def before_question(text, more, question)
    *rest, last = text.sub(LAST_QUESTION, '').strip.split(/\n{2,}/)
    return [last, more, question].join("\n\n") if rest.empty?

    bridge = last.exclude?('•') && last.size < 80 && last.match?(Motor2::QuestionGuard::OWN_BRIDGE)
    bridge ||= last.match?(Motor2::QuestionGuard::MISSING)
    (bridge ? [*rest, more, last, question] : [*rest, last, more, question]).join("\n\n")
  end

  # Después de la lista, sin las preguntas del modelo («¿Quieres fotos? También, ¿…?»): con dos, un «sí» no se sabe a cuál.
  def without_own_questions(text)
    lines = text.lines
    last_option = lines.rindex { |line| line.match?(/\A\s*[•\-*\d]/) } || -1
    after = lines[(last_option + 1)..].join.gsub(/(?:[^.!?\n]*,[ \t]*)?¿[^¿?]*\?/, '').gsub(/[^.!?\n]*,[ \t]*(?=\n|\z)/, '')
    "#{lines[0..last_option].join if last_option >= 0}#{after}".gsub(/\n{3,}/, "\n\n").strip
  end

  def company_question?(question)
    pending = @turn.open_question
    (pending.present? && Motor2::Skills::Qualify.asks?(question, pending)) || question.match?(Motor2::Skills::QuoteCart::OFFERED)
  end

  # «$230,000», «$1,200.50 USD», «$350 por hora».
  def list_price(amount, currency, unit = nil)
    return if amount.nil?

    number = ActiveSupport::NumberHelper.number_to_delimited(format('%.2f', amount).delete_suffix('.00'))
    ["$#{number}", (currency if currency.present? && currency != 'MXN'), (unit.present? ? "por #{unit}" : nil)].compact.join(' ')
  end

  # Un título capturado todo en mayúsculas se lee como grito en una lista: «FORD ESCAPE 2013» → «Ford Escape 2013»
  # (las siglas y las que llevan número se quedan: BMW, GX, 118i).
  def list_title(title)
    title.to_s.split.map { |w| w.match?(/\A\p{Lu}+\z/) && (w.size > 3 || w.match?(/[AEIOUÁÉÍÓÚ]/)) ? w.capitalize : w }.join(' ')
  end

  # Contestó que sí a «¿quieres verlas?» o pide más: el modelo a veces ofrecía otra cosa en vez de seguir con la lista.
  OFFERED_MORE = /Tengo otras? (\d+ )?opci(ón|ones)/
  YES = /\A\W*(s[ií]|claro|ok(ay)?|va|dale|sale|por\s?fa(vor)?|adelante|m[aá]ndame|p[aá]same|ens[eé][ñn]ame|mu[eé]strame|a\s+ver)\b/i
  MORE = /\b(m[aá]s|otras|las\s+dem[aá]s|el\s+resto)\b/i

  def wants_more?(last_reply, said)
    return false unless last_reply.to_s.match?(OFFERED_MORE) && said.to_s.split.size <= 6

    said.match?(YES) || said.match?(MORE)
  end
end
