# frozen_string_literal: true

# Campaña «Comunicar» — lo que el código cuida de la respuesta (Motor2::QuestionGuard#guard_turn), porque el modelo no
# siempre hace caso (pruebas con IA real, 2026-12-12):
#   - con «si no sabe → lo pasa a una persona», si dice que no tiene el dato o pregunta si lo pasa, se pasa ya;
#   - no cierra ofreciendo más («¿Quieres que te mande…?»): aquí no se persigue nada.
# Usa @mode, @decision, @trace, @config, @last_customer, #run y #clean.
module Motor2::CommunicateChecks
  include Motor2::CampaignChecks # «Cómo platica» de todas las campañas
  include Motor2::LeadChecks # Conseguir prospectos: contestó la última pregunta
  include Motor2::CommunicateKnown # lo que sí sabe

  # Dice que no sabe («no tengo ese dato»), no que algo no existe («no tenemos estacionamiento»).
  UNKNOWN_SAID = /\bno\s+(tengo|tenemos|encontr[[:alpha:]]+|cuento\s+con|contamos\s+con|dispongo\s+de|manejo)\b[^.!?\n]{0,40}
                  \b(datos?|informaci[oó]n|detalles?|respuesta|confirmad[oa]s?|confirmaci[oó]n)\b/xi
  ASKS_TO_PASS = /¿[^?]*\b(pas[eo]|comuni(que|co)|conect[eo]|canali(ce|zo))\b[^?]*\b(persona|equipo|asesor|alguien)\b[^?]*\?/i
  # La pregunta del final que ofrece algo. Una que aclara («¿de qué sucursal?») se queda.
  OFFER = /\s*¿\s*(te\s+gustar[ií]a|quieres|quisieras|deseas|te\s+(mando|env[ií]o|paso|ayudo|comparto)|necesitas|hay\s+algo|
           (en\s+qu[eé]|algo)\s+m[aá]s|te\s+puedo|puedo\s+ayudarte)[^¿?]*\?\s*[^\w\s¿?]*\s*\z/xi

  PASS_NOW = 'No sabes lo que preguntó: no le preguntes si quiere que lo pases. Llama YA pasar_a_humano (en el motivo, lo que ' \
             'preguntó) y despídete en una frase: no tienes ese dato y en un momento le contesta una persona del equipo.'
  PASS_TEXT = 'No tengo ese dato a la mano. En un momento te contesta una persona del equipo.'

  private

  def ensure_communicate(messages, text)
    return text unless @mode == :reply && @decision.nil? && @config.function.try(:communicate?)

    text = unknown_said(messages, text) if text.match?(Regexp.union(UNKNOWN_SAID, ASKS_TO_PASS)) && !other_topic?
    communicate_ending(text)
  end

  # Dice que no sabe: si sí lo sabe, lo contesta; si no, se pasa (o solo lo dice, como eligieron).
  def unknown_said(messages, text)
    return rewrite_with(messages, text, known_now) if campaign_question? && knows_answer?

    @config.function.not_found == 'handoff' ? pass_unknown(messages, text) : text
  end

  # «Campaña» es palabra nuestra, no del cliente: «…lo de la empresa y la campaña» → «…lo de la empresa».
  OUR_WORD = /\s+(?:y|o|ni)\s+(?:con\s+|de\s+)?(?:la|las|esta|nuestras?|sus?)\s+campañas?\b/i

  # «¿Quieres que te ayude con algo más?» después de contestar: sobra en cualquier campaña.
  FILLER = /\s*¿[^¿?]*\b(algo\s+m[aá]s|alguna?\s+(otra\s+)?(duda|cosa|pregunta))\b[^¿?]*\?\s*[^\w\s¿?]*\s*\z/i
  # «¿Eres técnico o distribuidor?»: para quién es sirve para contestar, no para interrogarlo (regla de la campaña).
  ASKS_IF_FITS = /\s*¿\s*(?:eres|es\s+usted|son\s+ustedes)\b[^¿?]*\?\s*\z/i
  NOTED = '¡Perfecto, gracias! 😊'

  # También al final (Motor2::Runner#call): una revisión posterior a veces lo volvía a escribir.
  def communicate_ending(text)
    return before_closing(text) if @decision.present?
    return text unless @mode == :reply
    return without_offers(text.to_s.gsub(OUR_WORD, '')) if no_offers?

    campaign? ? ask_going(text.to_s.sub(FILLER, '').sub(ASKS_IF_FITS, '').strip.presence || text) : text
  end

  def without_offers(text)
    tail = signature_tail(text)
    body = without_loose_end(text.delete_suffix(tail).sub(OFFER, '').strip)
    return "#{body}#{tail}" if body.present?

    @config.function.communicate? ? NOTED : text # «sí, lo vi» → solo ofrecía algo
  end

  # El modelo a veces escribe la firma de la empresa después del ofrecimiento: se aparta y se regresa.
  def signature_tail(text)
    sign = @config.voice.to_h['signature'].to_s.strip
    sign.present? ? text[/\s*#{Regexp.escape(sign)}\s*\z/i].to_s : ''
  end

  # «Entiendo, ¿hay algo más…?» → «Entiendo.»
  def without_loose_end(body) = body.match?(/[,;:]\z/) ? "#{body.sub(/[\s,;:]+\z/, '')}." : body

  # Comunicar nunca cierra ofreciendo; las demás campañas, no a un «gracias», a quien ya lo logró ni a un «ahorita lo hago».
  def no_offers?
    @config.function.try(:communicate?) || (campaign? && (farewell? || state['achieved'] || about_to_do_it?) && !@config.function.survey?)
  end

  def about_to_do_it?
    %w[external done].include?(@config.function.goal) && @last_customer.to_s.exclude?('?') &&
      @last_customer.to_s.match?(Motor2::Skills::CampaignNotes::WILL_DO)
  end

  # Lo pasa y sigue el mensaje final de la empresa: sin preguntas que ya nadie espera y, en Comunicar, si fue porque no
  # supo, primero que no tiene el dato.
  def before_closing(text)
    return text unless campaign? && handoff_closing? && %w[handoff relay].include?(@decision.first)

    text = text.gsub(/\s*¿[^?]*\?/, '').strip
    return text unless @config.function.communicate? && Motor2::Skills::QualifyFlow.asking_info?(@last_customer)

    Motor2::Functions::ProspectClosing.trim_reply(text).present? ? text : 'No tengo ese dato a la mano.'
  end

  # En Comunicar no hay «pregunta pendiente» que seguir.
  def no_advisor_ask = @config.function.try(:no_advisor) || Motor2::ReplyChecks::NO_ADVISOR

  def pass_unknown(messages, text)
    @trace.event(:revision, 'no sabe la respuesta: lo pasa a una persona')
    messages << { role: 'assistant', content: text } << { role: 'system', content: PASS_NOW }
    again = clean(run(messages))
    return again.presence || PASS_TEXT if @decision

    @decision = ['handoff', "Preguntó algo que no está en la información: «#{@last_customer.to_s.squish.first(200)}»"]
    PASS_TEXT
  end
end
