# frozen_string_literal: true

# Campaña «Invitar», confirmando en la plática — que nadie quede apuntado sin decirlo ni se quede sin la pregunta:
#   ensure_going  dijo que sí va y la IA no lo apuntó; o la IA dio por confirmado a quien no lo ha dicho
#   ask_going     «me interesa» o «sí»: se le pide que confirme (Motor2::CommunicateChecks#communicate_ending)
module Motor2::CampaignGoing
  private

  MARK_GOING = 'Ya dijo que sí va: llama YA confirmar_asistencia (asistira = true) y contesta lo que te regrese.'
  # «Gracias por confirmar», «quedas registrado», «tu lugar está apartado».
  CLAIMS_GOING = /\bgracias\s+por\s+confirmar|\b(quedas?|est[aá]s|quedaste|te\s+registr[eé]|te\s+apunt[eé]|te\s+anot[eé])(?![[:word:]])[^.!?¿]{0,20}
                  (registrad|apuntad|anotad|confirmad)|\blugar\b[^.!?¿]{0,20}\b(est[aá]|qued[aó])\s+(apartad|reservad|confirmad|asegurad)/xi

  def ensure_going(messages, text)
    return text unless confirms_here?
    return rewrite_with(messages, text, MARK_GOING) if going?

    text.match?(CLAIMS_GOING) ? rewrite_with(messages, text, Motor2::CampaignIntent::NOT_GOING_YET) : text
  end

  ASK_GOING = ['¿Confirmas tu lugar?', '¿Confirma su lugar?'].freeze

  # «¿Quieres que te confirme si asistirás?», «¿te mando más detalles?» a quien ya dijo que le interesa.
  LAST_ASK = /\s*¿[^¿?]*\?\s*[^\w\s¿?]*\s*\z/

  # «Me interesa», «sí», «ok»: el siguiente paso siempre es pedirle que confirme. Al final de todo (#communicate_ending).
  def ask_going(text)
    return text unless confirms_here? && text.present? && wants_more?
    return text if text.match?(PLAIN_ASK)

    "#{text.sub(LAST_ASK, '').rstrip} #{speak(ASK_GOING)}".strip
  end

  PLAIN_ASK = /¿\s*(?:me\s+)?(?:confirmas?|vas|vienes|asistir[aá]s?)(?![[:word:]])[^?]*\?/i
  INTERESTED = Regexp.union(Motor2::CampaignIntent::YES, /\A(?!.*\bno\b).*\binteres/i)

  def wants_more? = @last_customer.to_s.exclude?('?') && @last_customer.to_s.match?(INTERESTED)

  def confirms_here?
    function = @config.function
    @mode == :reply && @decision.nil? && campaign? && !state['achieved'] && function.goal == 'confirm' && function.event.present?
  end

  # Lo usa Motor2::AreaChecks#nothing_left.
  def campaign_nothing_left
    return unless campaign?

    @config.function.goal == 'confirm' ? "Con gusto. #{speak(ASK_GOING)}" : 'Con gusto te ayudo. ¿Qué te gustaría saber?'
  end
end
