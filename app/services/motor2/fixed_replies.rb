# frozen_string_literal: true

# Motor 2.0 — mensajes de la empresa que van tal cual, sin que los redacte el modelo (Motor2::Functions::ProspectInform;
# sin esas respuestas del asistente, nada de esto actúa):
#   - la despedida, si el cliente solo se despide: la conversación sigue abierta y el agente, activo (si vuelve a escribir, le
#     contesta). No se le manda dos veces seguidas ni se le busca después con recordatorios (state['goodbye'], Motor2::FollowUp);
#   - el contacto del asesor, si pide una persona: se le da y ya; no se pasa, asigna ni pausa. Si además preguntó otra cosa,
#     contesta el modelo y el código revisa que el contacto vaya (#ensure_shared_contact).
# Y con cualquiera de esos modos, el agente no promete que alguien le va a escribir (#ensure_no_follow_promise).
# Lo incluye Motor2::Runner.
module Motor2::FixedReplies
  # «Quiero hablar con un asesor» y poco más; más largo, trae algo que contestar.
  SHORT_REQUEST = 12
  PERSON = /\A\W*((un|una|con|el|la)\s+)*(asesora?|persona|humano|ejecutiv[oa]|vendedora?|agente)(\s+por\s+favor|\s+porfa)?\W*\z/i
  AGAIN = { 'usted' => 'Con gusto. Quedamos a sus órdenes.', 'tu' => '¡Con gusto! Aquí estamos si necesitas algo más.' }.freeze
  # «Se pondrán en contacto», «nuestro equipo le dará seguimiento», «ya le informé al equipo», «le paso con un asesor».
  FOLLOW_PROMISE = /se\s+pondr[aá]n?\s+en\s+contacto|\b(te|le|lo|la)\s+(contactar|escribir|llamar|buscar|atender)[aá]n?\b|
                    \b(dar[aáe]n?|brind\p{L}+|d[eé]n?)\s+seguimiento\b|\bya\s+(les?\s+)?(inform|avis|notifiqu)[eé]\b|
                    \bal\s+equipo\s+(ya\s+)?(les?\s+)?(inform|avis|notifiqu)[eé]|
                    \b(te|le|lo|la)\s+(paso|pas[eo]|pasar[eé]|comunico|transfiero|canalizo)\s+(con\b|al?\s+(una?|el\s+equipo|nuestr[oa]|asesora?)\b)|
                    \ben\s+(un\s+momento|breve)\s+(te|le|lo|la)\s+(atiend|escrib|contact|llam)\p{L}*/xi

  private

  def fixed_reply
    return nil unless @mode == :reply && @welcome.nil?

    farewell_reply || contact_reply
  end

  # El resultado del turno, sin modelo ni formato encima.
  def fixed_result(text)
    @trace.event(:empresa, 'mensaje de la empresa, tal cual')
    Motor2::Runner::Result.new(reply: text, trace: @trace.to_h, attachments: [], after: [], exact: true)
  end

  def farewell_reply
    text = company_farewell
    @state.values.delete('goodbye')
    return unless text && @said_before.present? && Motor2::Goodbye.said?(@last_customer)

    @state['goodbye'] = true
    return text unless same_text?(@said_before.last, text)

    AGAIN[@config.tone == 'usted' ? 'usted' : 'tu']
  end

  def company_farewell
    template = @config.function.farewell_message if @config.function.respond_to?(:farewell_message)
    Motor2::Welcome.render(template, contact: @conversation&.contact, agent_name: @config.display_name) if template.present?
  end

  def contact_reply = (shared_contact if asked_for_person? && @last_customer.split.size <= SHORT_REQUEST)

  # El mensaje con el contacto del asesor, si la empresa eligió solo darlo.
  def shared_contact
    return unless @config&.function.respond_to?(:shares_contact?) && @config.function.shares_contact?

    Motor2::Welcome.render(@config.function.answer(:handoff_message), contact: @conversation&.contact, agent_name: @config.display_name)
  end

  def asked_for_person? = shared_contact.present? && @last_customer.to_s.match?(Regexp.union(Motor2::Skills::QualifyFlow::HUMAN, PERSON))

  def ensure_shared_contact(_messages, text)
    return text unless @mode == :reply && asked_for_person? && !contact_said?(text)

    @trace.event(:revision, 'pidió una persona: va el contacto del asesor')
    [text, shared_contact].compact_blank.join("\n\n")
  end

  # El teléfono o la liga del contacto ya vienen en el texto (sin ellos, el mensaje completo).
  def contact_said?(text)
    keys = contact_keys(shared_contact)
    keys.any? ? keys.intersect?(contact_keys(text)) : same_text?(text, shared_contact)
  end

  def contact_keys(text)
    phones = text.to_s.scan(/\d[\d\s().-]{6,}\d/).map { |n| n.gsub(/\D/, '').last(10) }
    (phones + text.to_s.scan(KnowledgeBase::LinkGuard::URL_RE)).to_set
  end

  def same_text?(one, other) = Motor2::Skills::Qualify.normalize(one).include?(Motor2::Skills::Qualify.normalize(other))

  # Nadie le va a escribir: esa frase se quita (el resto del mensaje se queda).
  def ensure_no_follow_promise(_messages, text)
    return text unless @decision.nil? && no_follow? && text.match?(FOLLOW_PROMISE)

    @trace.event(:revision, 'prometió que alguien le escribe: se quita')
    lines = text.split("\n").map { |line| line.split(/(?<=[.!?])\s+/).grep_v(FOLLOW_PROMISE).join(' ') }
    lines.join("\n").gsub(/\n{3,}/, "\n\n").strip.presence || shared_contact || text
  end

  LAST_QUESTION = /\s*¿[^¿?]*\?[\s\p{Emoji_Presentation}]*\z/
  LINK_OFFER = /\b(liga|link|enlace)\b/i

  # El que solo informa no insiste: sin «¿le comparto la liga?» si la liga ya va en el mensaje o si se la acaba de ofrecer.
  def ensure_no_repeated_offer(_messages, text)
    return text unless @config.function.try(:informs?) && text[LAST_QUESTION].to_s.match?(LINK_OFFER)

    offered = @said_before.last(2).any? { |said| said[LAST_QUESTION].to_s.match?(LINK_OFFER) }
    return text unless offered || text.match?(KnowledgeBase::LinkGuard::URL_RE)

    text.sub(LAST_QUESTION, '').strip.presence || text
  end

  def no_follow?
    function = @config.function
    (function.respond_to?(:informs?) && function.informs?) || shared_contact.present?
  end
end
