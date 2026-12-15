# frozen_string_literal: true

# Campañas con IA — lo que el código cuida de «Cómo platica» (Motor2::Functions::CampaignTalk), porque el modelo no
# siempre hace caso (pruebas con IA real, 2026-12-14). Las llama Motor2::QuestionGuard#guard_turn:
#   ensure_person   pidió hablar con una persona: se pasa ya (le preguntaba «¿qué tema?» o le repetía el aviso)
#   ensure_opt_out  pidió que ya no le escriban: se respeta aunque la IA no use la herramienta
#   ensure_not_now  «no puedo ese día»: esta vez no, y se le pregunta por la próxima
#   ensure_unknown  con «una persona se lo confirma» o «solo lo dice», no pregunta si lo pasa; con la primera, lo promete
#                   en el mensaje y queda la nota para que alguien de verdad le conteste (una vez por pregunta)
# Algo que no tiene que ver («¿quién gana el mundial?») no es «no saber»: ni se pasa ni deja nota.
# Usa @mode, @decision, @trace, @config, @last_customer, @conversation, @tracking, #state y #after_send.
module Motor2::CampaignChecks
  include Motor2::CampaignIntent # qué quiso decir: la liga, «sí voy», «esta vez no», «no me escriban»
  include Motor2::CampaignGoing # Invitar: que confirme y que quede apuntado

  # «¿Puedo ir con una persona?» pregunta por un acompañante, no pide que lo atienda alguien.
  COMPANION = /\b(ir|voy|vamos|asistir|llevar|llevo|invitar|acompa[ñn])/i
  PERSON_TEXT = ['Claro, en un momento te atiende una persona del equipo.', 'Claro, en un momento le atiende una persona del equipo.'].freeze
  CONFIRMS = ['Una persona del equipo te lo confirma.', 'Una persona del equipo se lo confirma.'].freeze
  PROMISED = /\b(persona|equipo|asesor|asesora|alguien|compañer[oa])\b[^.!?\n]*\bconfirm/i

  # ¿Pidió una persona? También lo usa Motor2::Skills::Handoff para no releer la ficha antes de pasarlo.
  def asked_person?
    text = @last_customer.to_s
    campaign? && text.match?(Motor2::Skills::QualifyFlow::HUMAN) && !text.match?(COMPANION)
  end

  # Preguntó algo que no tiene que ver con la empresa (solo con la opción de «Cómo platica»).
  def other_topic?
    return @other_topic if defined?(@other_topic)

    @other_topic = campaign? && @config.function.off_topic_rule.present? && !asked_person? &&
                   Motor2::Skills::QualifyFlow.asking_info?(@last_customer) &&
                   !Motor2::AnswerCheck.new(account: @account).about_business?(message: @last_customer, business: campaign_topic)
  end

  private

  def campaign? = @config.function.is_a?(Motor2::Functions::CampaignSeller)

  # De qué trata, para saber si lo que pregunta viene al caso («¿dan de comer?» en un evento sí, aunque vendan software).
  EVENT_TOPIC = 'lo invitaron a un evento: su comida, estacionamiento, horario, lugar, cómo vestir, quién va o el clima SÍ son del negocio'

  def campaign_topic
    function = @config.function
    [business_text, function.answer(:offer_what), (EVENT_TOPIC if function.invite?)].compact_blank.join(' · ')
  end

  def ensure_person(_messages, text)
    return text unless @mode == :reply && @decision.nil? && asked_person?

    @trace.event(:revision, 'pidió una persona: se pasa')
    @decision = ['handoff', 'Pidió hablar con una persona.']
    handoff_closing? ? '' : speak(PERSON_TEXT)
  end

  # Pidió que ya no le escriban y la IA solo contestó («Lamento que te sientas así»): se respeta ya. En Comunicar también
  # «no me interesa», que ahí no significa otra cosa.
  def ensure_opt_out(_messages, text)
    return text unless campaign? && @mode == :reply && @decision.nil? && wants_out?

    key = ContactTrackings::OptOut.everything?(@last_customer, false) ? 'unsubscribe' : 'opt_out'
    @trace.event(:revision, 'pidió que no le escriban: se respeta')
    @decision = [key, @last_customer.to_s.squish.first(200)]
    Motor2::CampaignTouch.fill_contact(@config.function.reply_text(key), @conversation.try(:contact)).presence || text
  end

  NOT_INTERESTED = /\bno\s+(?:me|nos)\s+interesa/i
  # Encuesta (2026-12-15): «no quiero contestar encuestas» seguía con la pregunta. Solo el rechazo a CONTESTAR (no «no
  # quiero que tarden tanto», que es una respuesta).
  SURVEY_NO = /\bno\s+(?:quiero|deseo|voy\s+a|pienso)\s+(?:contestar|responder|hacer|llenar)\b|
               \bno\s+(?:contesto|respondo|hago)\s+(?:encuestas?|preguntas)\b|\bno\s+me\s+interesa\s+(?:la\s+|su\s+)?encuesta/xi

  def wants_out?
    said = @last_customer.to_s
    return true if ContactTrackings::OptOut.hard_requested_in?(said)
    return false if Motor2::Skills::QualifyFlow.asking?(said)

    ContactTrackings::OptOut.requested_in?(said) || (@config.function.communicate? && said.match?(NOT_INTERESTED)) ||
      (@config.function.survey? && said.match?(SURVEY_NO))
  end

  def ensure_not_now(_messages, text)
    return text unless @mode == :reply && @decision.nil? && soft_no?

    @trace.event(:revision, 'esta vez no: se le pregunta por la próxima')
    state['asked_future'] = true
    state['achieved'] = false
    @decision = ['not_now', @last_customer.to_s.squish.first(200)]
    Motor2::CampaignTouch.fill_contact(@config.function.reply_text('not_now'), @conversation.try(:contact)).presence || text
  end

  # Corre al principio (si no, la revisión de «dijo que lo hizo» recortaba «te paso con alguien» y quedaba «¿Quieres?») y al
  # final, porque las otras revisiones a veces reescriben el mensaje.
  def ensure_unknown(_messages, text)
    return text unless keeps_unknown?

    text = without_pass_offer(text)
    return text unless @config.function.not_found == 'advisor' && text.match?(Motor2::CommunicateChecks::UNKNOWN_SAID) && !other_topic?

    note_unknown
    text.match?(PROMISED) ? text : promise(text)
  end

  # Eligieron que no lo pase por no saber algo (Comunicar sí lo pasa; las guardadas de antes no tienen la opción).
  def keeps_unknown?
    campaign? && @mode == :reply && @decision.nil? && Motor2::Functions::CampaignTalk::NOT_FOUND.include?(@config.function.not_found)
  end

  # «…, pero si quieres te paso con alguien que te lo confirme. ¿Quieres?»
  PASS_CLAUSE = /,?\s*(pero\s+)?si\s+(quieres?|gustas?|prefieres?|lo\s+prefieres?),?\s+(te|le|lo)\s+(puedo\s+)?(pas|comuni|conect)[^.!?\n]*/i
  LOOSE_ASK = /\s*¿\s*(quieres?|te\s+parece)(\s+que\s+(lo\s+haga|(te|le)\s+ayude\s+con\s+eso))?\s*\?/i

  def without_pass_offer(text)
    out = text.sub(Motor2::CommunicateChecks::ASKS_TO_PASS, '').sub(PASS_CLAUSE, '')
    out = out.sub(LOOSE_ASK, '') if out != text || text.match?(Motor2::CommunicateChecks::UNKNOWN_SAID) # ya no hay a qué decir que sí
    out.squeeze(' ').gsub(/(?<!\.)\.\.(?!\.)/, '.').strip.presence || text
  end

  # «No tengo ese dato.» → «No tengo ese dato. Una persona del equipo te lo confirma.»
  def promise(text)
    sentence = text[/[^.!?¿\n]*#{Motor2::CommunicateChecks::UNKNOWN_SAID.source}[^.!?¿\n]*[.!?]?/xi].to_s
    said = "#{sentence.rstrip.sub(/[,;:.!?]?\z/, '.')} #{speak(CONFIRMS)} "
    text.sub(sentence, said).gsub(/\s+¿(\p{Ll})/) { " ¿#{Regexp.last_match(1).upcase}" }.squeeze(' ').strip
  end

  def note_unknown
    question = @last_customer.to_s.squish.first(200)
    asked = Array(state['unknown_asked'])
    return if question.blank? || asked.include?(question)

    state['unknown_asked'] = [*asked, question].last(10)
    @trace.event(:pendiente, "Quedó por confirmarle: «#{question}»")
    after_send { leave_note(question) }
  end

  def leave_note(question)
    return unless @tracking && @conversation

    Motor2::Delivery.note(@tracking, @conversation, "#{unknown_owner} ❓ No supe contestarle: «#{question}». Le dije que una persona se lo " \
                                                    'confirma: contéstale por aquí.'.strip)
  end

  # La @mención a quien atiende la conversación o a quien se pasan los de esta campaña.
  def unknown_owner
    user = @conversation.assignee || @config.account.users.find_by(id: @config.function.handoff_target[:user_id])
    user ? "[@#{user.name}](mention://user/#{user.id}/#{ERB::Util.url_encode(user.name)})" : ''
  end

  # De tú o de usted, como habla la empresa.
  def speak(texts) = Motor2::Welcome.usted?(@account) ? texts.last : texts.first
end
