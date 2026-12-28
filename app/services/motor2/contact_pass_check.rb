# frozen_string_literal: true

# Motor 2.0 — revisión del turno (Motor2::QuestionGuard#guard_turn): ya se le pidieron sus datos para pasarlo a un asesor
# (Motor2::Skills::QualifyPass) y el modelo no lo pasó: lo pasa el código, con lo que ya le contestó.
module Motor2::ContactPassCheck
  private

  # Pidió algo que la empresa dijo que le toca a un asesor («una cotización formal») y el modelo no lo pasó: se le pide una vez
  # y, si tampoco, lo pasa el código (o le pide sus datos, si toca).
  PASS_WHEN = 'El cliente pidió «%<topic>s», que le toca a un asesor. Contesta con lo que sepas y llama YA pasar_a_humano, sin ' \
              'preguntarle si quiere que lo pases.'

  def ensure_pass_when(messages, text)
    return text unless (topic = undecided_topic)

    @trace.event(:revision, "pidió «#{topic}»: le toca a un asesor")
    messages << { role: 'assistant', content: text } << { role: 'system', content: format(PASS_WHEN, topic: topic) }
    again = clean(run(messages))
    text = again if again.present? && !unsourced?(again)
    pass_topic(topic) ? with_advisor(text) : text
  end

  def undecided_topic = (qualify_skill&.advisor_topic if @mode == :reply && @decision.nil?)

  # true si lo pasó el código; false si ya lo pasó el modelo o primero se le piden sus datos.
  def pass_topic(topic)
    reason = "Pidió #{topic}"
    return false if @decision || qualify_skill.held_contact? || qualify_skill.hold_for_contact('handoff', reason)

    @decision = ['handoff', reason]
    true
  end

  def ensure_contact_pass(_messages, text)
    return text unless @mode == :reply && @decision.nil? && qualify_skill&.pass_due

    @trace.event(:revision, 'ya le había pedido sus datos: se pasa')
    @decision = qualify_skill.pass_now!
    with_advisor(text)
  end

  def with_advisor(text)
    return text unless say_advisor?(text)

    [without_last_question(text), "Un asesor #{@config.tone == 'usted' ? 'le' : 'te'} escribe por este chat."].compact_blank.join("\n\n")
  end

  # Va con un asesor, no lo dijo ya y no hay mensaje final de la empresa que lo diga.
  def say_advisor?(text)
    kind = @decision.first
    (kind == 'handoff' || @config.function.qualify_handoff?) && !text.match?(/\basesora?\b/i) && !Motor2::Skills::Finish.closing?(@config, kind)
  end
end
