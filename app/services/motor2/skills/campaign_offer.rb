# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) — Ofrecer y Reactivar: ya lo quiere, cuánto es por varios y «en enero» (pruebas de
# plática larga con IA real, 2026-12-14).
module Motor2::Skills::CampaignOffer
  private

  # «Lo quiero», «quiero contratar», «apártame uno»: no hace falta mandarle antes la información completa.
  WANTS_IT = /(?<![[:word:]])(?:(?:s[ií],?\s+)?(?:lo|la|los|las)\s+(?:quiero|compro|tomo|contrato)|
              me\s+(?:lo|la|los|las)\s+(?:llevo|quedo|apartas?|agendas?|reservas?|vendes?)|
              quiero\s+(?:contratar|comprar|apartar|agendar|reservar|pedir|el\s+servicio|uno|una|\d+)|
              (?:ap[aá]rta|ag[eé]nda|res[eé]rva)me(?:l[oa])?|d[oó]nde\s+pago|c[oó]mo\s+le\s+hago|
              (?:me|nos)\s+(?:pued[ea]s?n?|podr[ií]an?s?)\s+(?:llamar|contactar|marcar|buscar)|
              c[oó]mo\s+(?:pago|lo\s+(?:pago|compro|contrato)))(?![[:word:]])/xi

  NOT_YET = /(?<![[:word:]])(?:no|todav[ií]a|a[uú]n)\s+(?:me\s+)?(?:lo|la|los|las|quiero)(?![[:word:]])/i

  def wants_it?
    text = @turn.last_customer.to_s
    TrackingCampaigns::CampaignKit::INTEREST_KINDS.include?(function.purpose) && text.match?(WANTS_IT) && !text.match?(NOT_YET)
  end

  # «¿Cuánto por 2?» no es «lo quiero»: lo pasaba a la persona antes de tiempo.
  JUST_ASKING = 'Solo hizo una pregunta: contéstasela. Todavía no dice que lo quiere.'

  QUOTE_FIRST = 'Pidió su cotización: PRIMERO llama cotizar (con lo que pidió) y después esta herramienta.'

  # Por qué todavía no se pasa (nil: ya se puede).
  def not_yet_interested
    return { error: JUST_ASKING } if just_asking? && !asks_quote?

    { error: QUOTE_FIRST } if asks_quote? && trace.tools.none? { |t| t['name'] == 'cotizar' }
  end

  def asks_quote? = quote_first? && @turn.last_customer.to_s.match?(/\b(?:cot[ií]za|cotizaci[oó]n|presupuesto)/i)

  def just_asking?
    TrackingCampaigns::CampaignKit::INTEREST_KINDS.include?(function.purpose) && @turn.last_customer.to_s.include?('?') && !wants_it? &&
      !@turn.last_customer.match?(/\b(?:me|nos)\s+interesa/i) &&
      Motor2::Skills::QualifyFlow.asking_info?(@turn.last_customer)
  end

  # Dijo que sí y no hay «Información completa»: el flyer o la foto van con la respuesta de la IA.
  def said_yes?
    text = @turn.last_customer.to_s
    !content? && text.exclude?('?') && text.match?(Motor2::CampaignGoing::INTERESTED)
  end

  WANTS_NOTE = 'YA LO QUIERE: no le mandes la información completa ni le preguntes si la quiere. Da el siguiente paso ahora (tu ' \
               'herramienta para eso) y, si falta un dato, pregúntale solo ese.'

  WANTS_DATE = 'YA LO QUIERE: llama ver_horarios ahora (sin día si no lo dijo) y ofrécele esos horarios; no le preguntes qué día.'

  def wants_note
    return unless wants_it? && !state['achieved']

    function.appointment? ? WANTS_DATE : WANTS_NOTE
  end

  NUMBERS = { 'dos' => 2, 'tres' => 3, 'cuatro' => 4, 'cinco' => 5, 'seis' => 6, 'siete' => 7, 'ocho' => 8, 'nueve' => 9, 'diez' => 10 }.freeze
  QUANTITY = /(?<![[:word:]$.,])(\d{1,3}|#{NUMBERS.keys.join('|')})\s+(?:[[:alpha:]]+s|de\s+(?:ellos|ellas|esos|esas))(?![[:word:]])/i
  NOT_PIECES = /\A\S+\s+(?:toneladas|tons|pesos|d[ií]as|horas|meses|a[ñn]os|semanas|minutos|kil[oó]metros|metros|
                personas|puntos|pagos|mensualidades)/xi

  # «¿Y para 3 equipos?»: la cuenta la hace el código (la IA decía «el triple» porque no puede dar un precio que no vio).
  def quantity_note
    return unless %w[offer reactivate].include?(function.purpose) && pieces

    rows = TrackingCampaigns::OfferProducts.totals(config.account, function.answer(:products), function.answer(:valid_until), pieces)
    return if rows.empty?

    @turn.seen << rows.join("\n")
    "Por #{pieces}: #{rows.join('; ')}. Si pregunta cuánto sería, dile solo el total (sin escribir la multiplicación)."
  end

  # «¿Y para 3?»
  JUST_NUMBER = /\b(?:para|por|de)\s+(\d{1,3}|#{NUMBERS.keys.join('|')})\s*[?.!]*\s*\z/i

  def pieces
    text = @turn.last_customer.to_s
    found = text[JUST_NUMBER, 1] || text[QUANTITY, 1]
    return if found.nil? || text[QUANTITY].to_s.match?(NOT_PIECES)

    number = NUMBERS[found.downcase] || found.to_i
    number if number.between?(2, 500)
  end
end
