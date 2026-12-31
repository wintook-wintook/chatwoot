# frozen_string_literal: true

# «Precio y ofertas paso a paso» — primero el precio y cada oferta (beca, descuento, plazo) solo cuando el cliente objeta,
# una por mensaje y POR FICHA: Derecho y Psicología llevan cada una su cuenta (lo que el 1.0 hace con SIGUIENTE_OFERTA).
# La prende la función con sus rótulos (Motor2::Functions::ProspectInform#offer_labels); sin ellos, no existe.
#
# La secuencia la manda el código, no el modelo:
#   - lo que todavía no toca se le quita de la fuente (#filter, lo llama Motor2::Skills::Knowledge): no lo puede adelantar;
#   - qué quiso decir y de cuál habla lo interpreta una revisión corta con IA (Motor2::Skills::OfferReading);
#   - si objeta el precio o pregunta por las ofertas, el código le da al modelo la que sigue (el modelo no puede pedirla). Si
#     pregunta por las ofertas y no sabe el precio, van el precio y la primera juntos;
#   - un paso cuenta como dado solo si salió en el mensaje; su imagen ({{marcador}} de la ficha) va con él;
#   - si aun así adelanta, anuncia o niega otra (Motor2::Skills::OfferReview), se le pide
#     corregir y, si insiste, se quita esa frase (Motor2::OfferGuard).
#   memoria: state['offer_steps'] = { 'Licenciatura en Derecho' => 2 } (1 = el precio) · state['offer_now'] = la de ahora
#   (con ella la búsqueda no escoge la ficha de otra: Motor2::Skills::Knowledge#subjects)
class Motor2::Skills::OfferSteps < Motor2::Skills::Base
  include Motor2::Skills::OfferSubjects
  include Motor2::Skills::OfferReading
  include Motor2::Skills::OfferReview
  include Motor2::Skills::OfferSource

  def self.key = 'offer_steps'

  def on? = labels.size >= Motor2::OfferSheet::MIN_STEPS && sheets.any?

  def prepare(history)
    understand(history)
    state['offer_now'] = @named.first if @named.one?
    grant(state['offer_now']) if @wants && !@options && (@wants == :offer || given(state['offer_now']).positive?)
  end

  def instructions
    <<~TEXT.strip
      - PRECIO Y OFERTAS PASO A PASO (lo lleva el sistema, por separado para cada opción): da primero solo el precio normal. No
        ofrezcas #{offers_name} ni preguntes si quiere conocerlas. Cuando toca una, viene en LO QUE TOCA: da esa y nada más.
        Si no viene ninguna, no digas que sí hay ni que no hay: tus fuentes no te enseñan las que faltan.
        Las imágenes de las ofertas las manda el sistema: no escribas que las adjuntas.
    TEXT
  end

  def memory
    given_all = steps_given.filter_map do |title, count|
      "#{title}: #{sheets[title].steps.first(count).pluck(:label).join(', ')}" if sheets[title] && count.to_i.positive?
    end
    given_all.any? ? "YA LE DISTE (por opción): #{given_all.join(' | ')}." : ''
  end

  def turn_note
    return which_note if @options
    return exhausted_note if @exhausted
    return no_option_note if @wants && state['offer_now'].blank?
    return '' unless @granted

    why = @wants == :less ? 'objetó el precio' : 'preguntó por las ofertas'
    "LO QUE TOCA EN ESTE MENSAJE: #{why} de «#{@granted[:title]}». #{offer_text}\nDale SOLO eso, con sus datos exactos " \
      '(montos, vigencia, código y liga), y contesta lo demás que haya preguntado. No menciones otra ni digas que hay más o que ya no hay.'
  end

  # --- la fuente, sin lo que todavía no toca (Motor2::Skills::Knowledge) ---------------------------------------------
  def filter(found)
    found.each do |source|
      source[:resultados] = Array(source[:resultados]).map do |row|
        title = row[:codigo]
        next row unless row[:informacion] && all_sheets[title]

        looked_up << main_title(title)
        row.merge(informacion: all_sheets[title].visible(shown(main_title(title))))
      end
    end
  end

  def sheet?(title) = all_sheets.key?(title)

  # Ya trae lo que toca (la oferta o preguntar cuál): no hace falta que busque (Motor2::OfferGuard#unsearched_question?).
  def answered? = @granted.present? || @exhausted.present? || @options.present?

  # Las imágenes de las ofertas las manda el código: el modelo no las escoge (Motor2::Skills::Files).
  def owns_file?(name) = files.include?(name.to_s.downcase)

  # Lo que se dio de verdad: se anota y su imagen y su liga van con el mensaje.
  def polish(reply)
    text = Motor2::OfferGuard.without_placeholders(reply.to_s)
    note_price(text)
    text = with_asked_link(text) unless @granted
    return text unless @granted && granted_said?(text)

    steps_given[@granted[:title]] = @granted[:step]
    trace.event(:oferta, "#{@granted[:title]}: paso #{@granted[:step]} de #{sheets[@granted[:title]].steps.size}")
    @turn.attach(granted_step[:file]) if granted_step[:file]
    with_link(text)
  end

  private

  def labels = config.function.respond_to?(:offer_labels) ? config.function.offer_labels : []

  # { título => Motor2::OfferSheet } de las predefinidas de la cuenta que traen esos renglones.
  def all_sheets
    @all_sheets ||= if Array(config.sources).include?(Motor2::Search::NO_CANNED)
                      {}
                    else
                      config.account.canned_responses.where.not(content_is_prompt: true).order(:id).pluck(:short_code, :content)
                            .to_h { |title, content| [title, Motor2::OfferSheet.new(title, content, labels)] }.select { |_, sheet| sheet.valid? }
                    end
  end

  def files = @files ||= all_sheets.values.flat_map { |s| s.steps.pluck(:file) }.compact.to_set(&:downcase)

  def steps_given = (state['offer_steps'] ||= {})

  def given(title) = title && sheets[title] ? steps_given[title].to_i.clamp(0, sheets[title].steps.size) : 0

  # Hasta qué paso ve el modelo en este turno.
  def shown(title) = [given(title), 1, (@granted[:step] if @granted && @granted[:title] == title)].compact.max

  def looked_up = (@looked_up ||= Set.new)

  # La que sigue; si todavía no sabe el precio, el precio y la primera juntos.
  def grant(title)
    sheet = sheets[title]
    return unless sheet
    return @exhausted = title if given(title) >= sheet.steps.size

    @granted = { title: title, step: [given(title) + 1, 2].max, price: given(title).zero? }
    @turn.seen << offer_text
  end

  def granted_step = sheets[@granted[:title]].steps[@granted[:step] - 1]

  def granted_said?(text) = sheets[@granted[:title]].said?(@granted[:step], text)

  def link = sheets[@granted[:title]].link

  # Lo que lleva este mensaje, y lo que le faltó.
  def due = [(sheets[@granted[:title]].steps.first if @granted[:price]), granted_step].compact

  def missing(text)
    sheet = sheets[@granted[:title]]
    due.reject { |step| sheet.said?(sheet.steps.index(step) + 1, text) }
  end

  def offer_text = [*due.pluck(:text), ("Liga: #{link}" if link)].compact.join("\n")

  def with_link(text) = link && !text.match?(KnowledgeBase::LinkGuard::URL_RE) ? "#{text}\n#{link}" : text

  def exhausted_note
    "YA LE DISTE TODAS LAS OFERTAS de «#{@exhausted}»: dile con amabilidad que esa es la mejor opción disponible, sin repetirla ni inventar otra."
  end

  def which_note
    "EL CLIENTE NO HA DICHO CUÁL: lo que escribió puede ser #{@options.map { |o| "«#{o}»" }.join(', ')}. Pregúntale cuál le interesa, en una " \
      'frase y nombrándolas; todavía no des precio ni datos de ninguna. Lo demás que haya preguntado, contéstalo.'
  end

  def no_option_note
    "Preguntó por #{offers_name} o por pagar menos sin decir de cuál opción: dile que depende de cuál le interese y pregúntale cuál, sin dar montos."
  end

  def offers_name
    word = sheets.values.first&.offer_words&.first
    word ? "#{word}s u otras ofertas" : 'ofertas o descuentos'
  end

  # El precio cuenta como dado si salió en el mensaje.
  def note_price(text)
    told = price_titles(text).select { |t| sheets[t]&.said?(1, text) }
    told.each { |t| steps_given[t] = 1 if given(t).zero? }
    state['offer_now'] = told.first if told.one?
  end

  # Varias fichas cuestan lo mismo: con más de una, solo las que nombró el cliente o la respuesta.
  def price_titles(text)
    titles = [*@named, *looked_up].uniq
    return [state['offer_now']].compact if titles.empty?

    titles.one? ? titles : titles & [named_in(@said), named_in(text)].select(&:one?).flatten
  end
end
