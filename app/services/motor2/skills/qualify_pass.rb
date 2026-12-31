# frozen_string_literal: true

# «Calificar» — los datos del cliente y el paso al asesor (2026-12-24; lo eligió la empresa: Motor2::Functions::ProspectAdvisor).
# Lo incluye Motor2::Skills::Qualify. Sin esas respuestas, nada de esto actúa.
#   - los datos se piden una sola vez, cuando toca, al final de un mensaje que ya contestó (los asegura required_question);
#   - si al pasarlo faltaban, se piden y en su siguiente mensaje se pasa aunque no los dé (lo asegura el código:
#     Motor2::ReplyChecks#ensure_contact_pass); si ya no contesta, lo pasa Motor2::ContactPassJob: nadie se queda sin asesor;
#   - con «sigue contestando», ya pasado no vuelve a calificar, pasar, descartar ni despedirse.
#   memoria: state['contact_asked'] = true · state['pass_pending'] = { 'kind' => 'handoff|qualified', 'reason' } ·
#            state['passed'] = true
module Motor2::Skills::QualifyPass
  PASSED_NOTE = 'YA LO PASASTE CON UN ASESOR, que todavía no le escribe. Mientras, sigue ayudándole: contesta lo que pregunte y ' \
                'dale opciones como siempre. No te despidas, no le digas otra vez que lo pasas ni le pidas más datos. Solo si ' \
                'pregunta por el asesor, dile que ya está avisado y que le escribe por este mismo chat.'
  # Pregunta por alguno de los datos del contacto.
  ASKS_CONTACT = /¿[^¿?]*(\b[ts]u\s+(nombre|correo|email|empresa|ciudad)\b|c[oó]mo\s+(te\s+llamas|se\s+llama)|
                  \b(qu[eé]|cu[aá]l)\s+(es\s+tu\s+|es\s+su\s+)?ciudad)[^¿?]*\?/xi
  # Le interesa algo concreto (de cualquier giro): no basta con que se lo hayan ofrecido.
  INTEREST = /\bme\s+(interesa|gusta|gust[oó]|late|llama\s+la\s+atenci[oó]n|encant)|\b(lo|la|los|las)\s+quiero\b|
              \bquiero\s+(es[eoa]|est[eoa]|comprar|contratar|agendar|apartar|reservar)\b|\bapart(o|ar|arl[oa])\b|\breserv(o|ar|arl[oa])\b|
              \bm[aá]s\s+(informaci[oó]n|info|detalles)\s+(de|del|sobre)\b/xi
  # Lo pidieron antes para algo que sí los necesita: ahí no se le quita la pregunta.
  NEEDS_CONTACT = %w[ver_horarios agendar_cita cotizar].freeze

  # ¿Con esta decisión lo tiene un asesor y el agente sigue contestando?
  def self.keeps?(function, kind)
    return false unless function.respond_to?(:keeps_attending?) && function.keeps_attending?

    kind.to_s == 'handoff' || (kind.to_s == 'qualified' && function.qualify_handoff? && !function.appointment?)
  end

  def passed? = state['passed'].present?

  # --- lo de Calificar, con lo de aquí encima ---------------------------------------------------------------------
  def prepare(history)
    @pass_due = state['pass_pending'].presence
    super
  end

  # Ya pasado, solo guarda lo que conteste.
  def tools = passed? ? super.first(1) : super

  def memory = passed? ? PASSED_NOTE : super

  def turn_note
    return PASSED_NOTE if passed?

    pass_due ? pass_note : super
  end

  def required_question
    return nil if passed? || pass_due
    return super if state['qualified'] || (@turn.respond_to?(:welcome_asks?) && @turn.welcome_asks?)

    contact_question || super
  end

  def must_handoff? = !passed? && !@held_contact && !function.try(:shares_contact?) && super

  # Con lo que faltaba pedirle, este es el turno en que ya se pasa: { 'kind', 'reason' } o nil.
  def pass_due = @pass_due

  def held_contact? = @held_contact.present?

  # Lo que pidió en su último mensaje y la empresa dijo que le toca a un asesor.
  def advisor_topic
    function.advisor_topic(@last_customer) if function.respond_to?(:advisor_topic) && !passed? && !pass_due
  end

  # Antes de pasarlo (o calificarlo) faltan sus datos y no se le han pedido: se piden en este mensaje. nil = que pase ya.
  def hold_for_contact(kind, reason)
    return nil if contact_time.nil? || passed? || human_requests_again?
    return nil if state['contact_asked'] && !@held_contact

    missing = missing_contact
    return nil if missing.empty?

    @held_contact = state['contact_asked'] = true
    state['pass_pending'] = { 'kind' => kind, 'reason' => reason.to_s.strip.first(500) }
    { error: "Antes de pasarlo pídele su #{missing.join(' y ')}, una sola vez. En ESTE mensaje: primero contesta lo que preguntó " \
             "o pidió, dile que un asesor lo atiende y termina con «#{function.contact_question(missing)}». En su siguiente " \
             'mensaje lo pasas, aunque no los dé.' }
  end

  # El código lo pasa si el modelo no lo hizo (Motor2::ReplyChecks#ensure_contact_pass).
  def pass_now!
    state['qualified'] = true if pass_due['kind'] == 'qualified'
    pass_due.values_at('kind', 'reason')
  end

  # Lo que se ve al final del turno: si le pidió los datos y, donde no tocaba, sin esa pregunta.
  def polish(reply)
    settle if @turn.decision
    return super if contact_time.nil?

    text = reply.to_s
    return text unless text.match?(ASKS_CONTACT)
    return without_contact_question(text) if unasked_contact?(text)

    state['contact_asked'] = true
    text
  end

  private

  # Decidió: ya no queda nada por pasar y, si el agente sigue contestando, un asesor ya lo tiene.
  def settle
    state.values.delete('pass_pending')
    state['passed'] = true if Motor2::Skills::QualifyPass.keeps?(function, @turn.decision.first)
  end

  def function = config.function

  def contact_time = (function.contact_time if function.respond_to?(:contact_time))

  def missing_contact = function.missing_contact(@turn.conversation&.contact, @turn.noted_contact)

  def qualified(args)
    held = hold_for_contact('qualified', args['resumen']) unless state['qualified']
    return held if held

    result = super
    keep = @turn.decision&.first == 'qualified' && Motor2::Skills::QualifyPass.keeps?(function, 'qualified') && !closing_now?
    keep ? { ok: true, nota: Motor2::Skills::Handoff::KEEP_NOTE } : result
  end

  # Insistió en hablar con una persona: no se le detiene por un dato.
  def human_requests_again? = @human_requests.to_i >= 2

  # La pregunta de sus datos, si toca en este mensaje.
  def contact_question
    return unless contact_time && (@held_contact || contact_turn?)

    missing = missing_contact
    function.contact_question(missing) if missing.any?
  end

  def contact_turn?
    return false if state['contact_asked'] || @last_customer.blank?

    { 'start' => :first_real_message?, 'interest' => :interested? }[contact_time]&.then { |check| send(check) } || false
  end

  def interested? = @last_customer.match?(INTEREST) || trace.tools.any? { |t| t['name'] == 'ver_unidad' && t['ok'] }

  # Con puro «hola» no: todavía no hay nada que contestarle.
  def first_real_message? = !ContactTrackings::WelcomeMessage.only_greeting?(@last_customer)

  # El modelo los pidió por su cuenta: con «no pedirlos» o «antes de pasarlo», esa pregunta no va (salvo que sea una de las
  # preguntas de la empresa, o la cita o la cotización los necesite).
  def unasked_contact?(text)
    return false unless %w[never before].include?(contact_time) && !@held_contact
    return false if trace.tools.any? { |t| NEEDS_CONTACT.include?(t['name']) }

    questions.none? { |q| Motor2::Skills::Qualify.asks?(text[ASKS_CONTACT], q[:ask]) }
  end

  def without_contact_question(text)
    # Con la frase que la introduce («Para ayudarte mejor, ¿me das tu nombre?»).
    rest = text.sub(/[^.!?\n]*#{ASKS_CONTACT.source}/xi, '').gsub(/\n{3,}/, "\n\n").strip
    rest.presence || text
  end

  def pass_note
    kind = pass_due['kind'] == 'qualified' ? 'prospecto_calificado' : 'pasar_a_humano'
    'Ya le pediste sus datos para pasarlo con un asesor: si los dio, guárdalos con actualizar_contacto. En ESTE mensaje contesta lo ' \
      "que haya preguntado y llama #{kind}, aunque no los haya dado; no se los vuelvas a pedir."
  end
end
