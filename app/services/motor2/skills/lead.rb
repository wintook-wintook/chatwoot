# frozen_string_literal: true

# «Preguntas al interesado» — campaña Conseguir prospectos (2026-12-17): cuando YA mostró interés, la IA le hace hasta 4
# preguntas de la empresa y luego sigue con lo suyo (pasarlo a una persona o darle horarios). Es Calificar
# (Motor2::Skills::Qualify: secuencia por código, respuestas que ya dio de pasada) sin temperatura ni «prospecto
# calificado». No estorba: cada pregunta se hace cuando mucho MAX_TRIES veces; si no la contesta, se sigue sin ella.
# Por correo van todas juntas, en un solo mensaje, una vez.
#
#   skills.lead = { 'on' => true }  (lo prende Motor2::Functions::CampaignSeller con brief['lead'])
#   memoria: state['lead'] = 'asking' → 'done' · state['answers'] · state['lead_tries'] = { '1' => 1 }
# La empieza y la termina Motor2::Skills::CampaignLead; a quien deja de contestar lo pasa TrackingCampaigns::QuietLeads.
class Motor2::Skills::Lead < Motor2::Skills::Qualify
  MAX_TRIES = 2
  NO_ANSWER = 'no contestó'

  def self.key = 'lead'

  def on? = config.skill_on?(key) && state['lead'] == 'asking'

  def tools
    [fn('guardar_respuesta', 'Guarda lo que contestó a una de las preguntas (en cuanto lo diga).',
        { numero: { type: 'integer', description: 'El número de la pregunta' }, respuesta: STR }, %w[numero respuesta])]
  end

  def instructions
    "PREGUNTAS AL INTERESADO (ya dijo que le interesa; hazlas TAL CUAL, en este orden, y ninguna otra):\n" \
      "#{questions.map { |q| "#{q[:number]}. «#{q[:ask]}»" }.join("\n")}"
  end

  def memory
    answers.any? ? "LO QUE YA CONTESTÓ: #{answers.map { |q, a| "#{q} → #{a}" }.join(' | ')}" : ''
  end

  def call(_name, args) = save(args)

  def prepare(history)
    @last_said = Array(history).last.to_h[:content].to_s
    super
    return unless Array(history).last.to_h[:role].to_s == 'user'

    email? ? skip(pending) : count_try
  end

  def turn_note
    return attempt_note.to_s if @turn.attempt?
    return done_note if complete?

    [just_asked_note, "Termina tu mensaje con la pregunta pendiente, tal cual: «#{pending.first[:ask]}»."].compact.join("\n")
  end

  def required_question = complete? || @turn.attempt? || email? ? nil : pending.first[:ask]

  def complete? = pending.empty?

  def pending_list = pending

  # Motor2::CampaignIntent: lo que contesta a una pregunta no es «esta vez no» («ya tengo proveedor»).
  def answering? = @just_asked.present?

  # Las que faltan cuando apenas mostró interés (Motor2::Skills::CampaignLead).
  def start(history)
    extract_answers(history)
    pending
  end

  # También en el chat de prueba de la campaña, que no tiene conversación.
  def email?
    inbox = @turn.tracking&.inbox || @turn.conversation.try(:inbox) || config.campaign&.inbox
    inbox.try(:email?) || false
  end

  private

  def questions = config.function.lead_questions

  # Solo cuenta lo que dijo el cliente: los mensajes de la campaña ya nombran el servicio («aire acondicionado») y se tomaba
  # como su respuesta con un simple «me interesa». De lo nuestro va nada más la pregunta que se le acaba de hacer.
  def extract_answers(history)
    said, ours = Array(history).partition { |message| message.to_h[:role].to_s == 'user' }
    asked = pending.reverse.find { |q| self.class.asks?(ours.last.to_h[:content].to_s, q[:ask]) }
    said.insert(-2, { role: 'assistant', content: asked[:ask] }) if asked && said.any?
    super(said)
  end

  # No contestó la que se le hizo: otra oportunidad y, si tampoco, se sigue sin ella. Una duda suya no gasta la oportunidad.
  def count_try
    return unless @just_asked && pending.include?(@just_asked) && !Motor2::Skills::QualifyFlow.asking_info?(@last_said)

    tries = (state['lead_tries'] ||= {})
    number = @just_asked[:number].to_s
    tries[number] = tries[number].to_i + 1
    skip([@just_asked]) if tries[number] >= MAX_TRIES
  end

  def skip(list) = list.each { |q| answers[q[:ask]] = NO_ANSWER }

  NEXT = {
    'relay' => 'llama le_interesa con un resumen de lo que necesita.',
    'slots' => 'llama ver_horarios y ofrécele 2 o 3 de los que regrese, tal cual (NUNCA inventes horarios).',
    'link' => 'mándale la liga de reservas para que elija día y hora; NO le des horarios.',
    'both' => 'llama ver_horarios y ofrécele 2 o 3 de los que regrese, y dale también la liga de reservas.'
  }.freeze

  def done_note = "YA TIENES SUS RESPUESTAS: no hagas más preguntas. Si preguntó algo, contéstalo; luego #{next_step}"

  def next_step
    return NEXT['relay'] unless config.function.goal == 'appointment'

    NEXT[booking_offer] || NEXT['slots']
  end

  def all_answered_note = done_note
end
