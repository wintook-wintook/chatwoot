# frozen_string_literal: true

# Motor 2.0 › «Plática» (2026-12-09, plática guiada): el fondo del comportamiento de TODOS los agentes listos, no un
# arreglo por síntoma. Cinco piezas:
#   1. Memoria de la plática: lo que ya pasó (saludó, horarios y ligas que dio, datos que pidió, qué busca) va en
#      «LO QUE YA PASÓ» y el código no deja que lo repita (ConversationPolish).
#   2. Etapas: entender → opciones → dudas → cerrar (ConversationFacts#stage). «LO QUE TOCA AHORA» en cada turno; los
#      horarios no se abren antes de entender qué busca (slots_gate, lo revisa Motor2::Skills::Appointments).
#   3. Intentos, no muros: un dato que no tiene o que ya se le pidió 2 veces se acepta y se sigue (queda en
#      state.contact como «NO LO TIENE»: Calificar, citas y cotización ya no lo exigen) y el equipo ve una nota. Lo
#      mismo una pregunta para calificar que ya se le hizo 2 veces sin respuesta (state['answers'] «SIN RESPUESTA»).
#   4. Entender el mensaje (Motor2::Understanding): qué quiere y de qué habla → ver todo, otra opción, la foto o el
#      dato de ESA unidad; un archivo general nunca va en lugar de su foto (photo_request?, lo revisa Files).
#   5. Datos tal cual de sus fuentes: sin juicios que la ficha no dice (y Motor2::Runner#unsourced? revisa los números).
# La prende Motor2::Guided (la cuenta puede apagarla). Solo agentes de una función (agentes listos).
#
#   memoria: state['platica'] = { 'busca' => 'sedán familiar', 'opciones' => true, 'avisado' => ['correo'] }
class Motor2::Skills::Conversation < Motor2::Skills::Base
  include Motor2::Skills::ConversationFacts
  include Motor2::Skills::ConversationPolish

  NOT_GIVEN = 'NO LO TIENE'
  NO_ANSWER = 'SIN RESPUESTA (se le preguntó 2 veces)'
  SEARCH_TOOLS = %w[buscar_unidades ver_mas_unidades buscar_en_fuentes recomendar buscar_en_catalogo].freeze
  STAGES = {
    'entender' => 'Entiende qué busca o necesita: pregúntalo (una pregunta) o, si ya lo dijo, búscalo. Todavía no ofrezcas ' \
                  'cita ni pidas datos de contacto.',
    'opciones' => 'Ya dijo qué busca: muéstrale opciones con tus herramientas (inventario, catálogo o tus fuentes) antes de ' \
                  'ofrecer cita.',
    'dudas' => 'Resuelve lo que pregunte con tus fuentes. Cuando le interese algo, invítalo UNA vez al siguiente paso.',
    'cerrar' => 'Ya le diste horarios: contesta lo que pregunte y ayúdale a escoger uno; no repitas la lista.',
    'cerrado' => 'Lo principal ya quedó (cita o decisión): ayúdale con lo que pida, sin volver a empujar.'
  }.freeze

  def self.key = 'conversation'

  # Sin plática leída todavía (el prompt se puede armar antes de prepare): todo vacío.
  def initialize(turn)
    super
    facts_from([])
  end

  def on? = config.function.present? && Motor2::Guided.on?(config.account)

  def instructions
    <<~TEXT.strip
      - PLÁTICA: lee «LO QUE YA PASÓ» y «LO QUE TOCA AHORA» y síguelos. No repitas listas (horarios, opciones) ni ligas
        que ya diste: refiérete a ellas («los horarios que te pasé»). Si el cliente no tiene un dato o no lo quiere dar,
        acéptalo y sigue sin él.
      - Datos de unidades, productos o servicios: tal cual salen de tus herramientas, sin calificarlos («buen kilometraje»,
        «excelente estado», «gran precio») si la ficha no lo dice.
    TEXT
  end

  def prepare(history)
    facts_from(history)
    @understood = understand(history)
    remember!('busca', understood['busca']) if understood['busca'].present?
    accept_refusals
    skip_unanswered
  end

  def memory
    lines = [*talk_lines, *offer_lines]
    lines.any? ? "LO QUE YA PASÓ EN ESTA PLÁTICA:\n#{lines.join("\n")}" : ''
  end

  def turn_note
    return '' if @turn.attempt?

    [understood_line, "LO QUE TOCA AHORA (etapa: #{stage}): #{STAGES[stage]}", *directives].compact_blank.join("\n")
  end

  def polish(reply)
    remember!('opciones', true) if @turn.trace.tools.any? { |t| SEARCH_TOOLS.include?(t['name']) && t['ok'] }
    return reply if reply.blank?

    without_judgments(without_repeats(without_greeting(reply)))
  end

  # Motor2::Skills::Appointments: antes de entender qué busca (o de enseñarle opciones) no se dan horarios, salvo que
  # el cliente pida la cita.
  # Atención a clientes decide por áreas (Motor2::Skills::Areas): ahí no aplica.
  def slots_gate
    return nil if asks_cita? || config.skill_on?('areas') || %w[entender opciones].exclude?(stage)

    first = stage == 'entender' ? 'Todavía no sabes qué busca: pregúntale primero (o búscalo si ya lo dijo).' : 'Primero muéstrale opciones.'
    { error: "#{first} Los horarios van después, cuando le interese algo." }
  end

  # Motor2::Skills::Files: pidió la foto de una unidad; un archivo general no va en su lugar.
  def photo_request? = wants == 'foto' && focus_unit.present?

  def understood = @understood || {}

  private

  def wants = understood['quiere']

  def talk_lines
    lines = []
    lines << '- Ya saludaste: no vuelvas a saludar.' if greeted?
    lines << "- Busca: #{memory_flag('busca')}." if memory_flag('busca').present?
    lines << "- No tiene: #{not_given.join(', ')}. No se lo vuelvas a pedir; sigue sin eso." if not_given.any?
    lines
  end

  def offer_lines
    lines = []
    lines << "- Ya le diste estos horarios: #{slot_labels.join('; ')}. No repitas la lista." if slots_ever_shown?
    lines << '- Ya le diste la liga para reservar: no la repitas salvo que la pida.' if link_ever_sent?
    lines
  end

  def understand(history)
    return nil if @turn.attempt? || @customer.blank?

    result = Motor2::Understanding.new(config.account, history, offered: Array(state['unidades']).pluck('titulo')).call
    trace.event(:entendio, result.slice('quiere', 'busca', 'sobre', 'no_tiene').compact_blank.to_json) if result
    result
  end

  def understood_line
    return nil if understood.blank?

    about = (unit = focus_unit) && understood['sobre'] ? " sobre «#{unit.title}»" : ''
    "LO QUE PIDE EN ESTE MENSAJE: #{wants}#{about}#{" (busca: #{understood['busca']})" if understood['busca'].present?}."
  end

  def directives
    [see_all_note, other_option_note, unit_note, refusal_note]
  end

  def see_all_note
    return unless wants == 'ver_todo' && config.skill_on?('units')

    'Pregunta qué tienen: usa buscar_unidades sin lo_que_busca (todo lo disponible) y dale opciones variadas, no solo un tipo.'
  end

  def other_option_note
    return unless wants == 'otra_opcion' && config.skill_on?('units')

    'Quiere algo distinto. Si nombra algo concreto (marca, modelo, tipo), búscalo con buscar_unidades; si solo pide ' \
      '«otro», usa ver_mas_unidades y, si ya no hay, busca con algo más amplio antes de decir que no hay.'
  end

  def unit_note
    unit = focus_unit
    return general_photos_note if wants == 'foto' && unit.nil?
    return unless unit && %w[foto detalle].include?(wants)
    return "Pregunta un dato de «#{unit.title}»: usa ver_unidad con numero #{focus_number} y dile solo lo que diga la ficha." if wants == 'detalle'
    return "Pide fotos de «#{unit.title}»: usa ver_unidad con numero #{focus_number} (las fotos se mandan solas)." if unit.photos.attached?

    no_photos_note(unit)
  end

  # 2026-12-17: pide fotos sin que se sepa de cuál (todavía no se le ofreció nada): lo que la empresa dejó en sus respuestas.
  def general_photos_note
    return unless config.skill_on?(:knowledge)

    'Pide fotos en general: PRIMERO usa buscar_en_fuentes con «catálogo fotos» y, si la empresa tiene una respuesta con su ' \
      'catálogo o una liga para ver fotos, mándala tal cual (con su liga).'
  end

  # 2026-12-17: sin fotos en el inventario, primero lo que la empresa dejó en sus respuestas (la liga de su catálogo o de
  # sus fotos); antes se le decía que no había y se ofrecía la visita aunque la empresa sí tuviera dónde verlas.
  def no_photos_note(unit)
    if config.skill_on?(:knowledge)
      return "«#{unit.title}» no tiene fotos en el inventario. PRIMERO usa buscar_en_fuentes con «catálogo fotos»: si la " \
             'empresa tiene una respuesta con su catálogo o una liga para ver fotos, mándala tal cual (con su liga). Solo si no ' \
             'hay, díselo con naturalidad y ofrece otra cosa (un dato, verla en persona). No mandes otro archivo en su lugar.'
    end

    "«#{unit.title}» no tiene fotos en el inventario: díselo con naturalidad y ofrece otra cosa (un dato, verla en " \
      'persona). No mandes otro archivo en su lugar.'
  end

  def refusal_note
    fields = Array(@refused_now)
    return if fields.empty?

    phone = config.skill_on?('appointments') ? ' (la cita va con su teléfono)' : ''
    "No tiene #{fields.join(' ni ')} (o no lo quiere dar): acéptalo y sigue; no se lo vuelvas a pedir#{phone}."
  end

  # Lo que no tiene (o ya se le pidió 2 veces) cuenta como dado: ya no se exige. El equipo lo ve en una nota.
  def accept_refusals
    function = config.function
    return unless function.respond_to?(:missing_contact)

    missing = function.missing_contact(@turn.conversation&.contact, @turn.noted_contact)
    @refused_now = refused_fields(missing)
    @refused_now.each { |field| @turn.noted_contact[field] = NOT_GIVEN }
    team_note(@refused_now)
  end

  # Calificar (Motor2::Skills::Qualify): la pregunta que ya se le hizo MAX_ASKS veces y sigue sin respuesta ya no se exige.
  def skip_unanswered
    function = config.function
    return unless function.respond_to?(:questions)

    answers = (state['answers'] ||= {})
    function.questions.each do |q|
      next if answers.key?(q[:ask]) || @assistant.count { |text| Motor2::Skills::Qualify.asks?(text, q[:ask]) } < MAX_ASKS

      answers[q[:ask]] = NO_ANSWER
      trace.event(:platica, "ya no insiste con «#{q[:ask]}» (se la hizo #{MAX_ASKS} veces)")
    end
  end

  def not_given = @turn.noted_contact.select { |_k, v| v == NOT_GIVEN }.keys

  def team_note(fields)
    fresh = fields - Array(memory_flag('avisado'))
    return if fresh.empty?

    remember!('avisado', Array(memory_flag('avisado')) | fresh)
    return if test?

    text = "🤖 #{config.name}: no dio su #{fresh.join(' ni ')} (no lo tiene o no lo quiso dar)."
    @turn.after_send { Motor2::Delivery.note(@turn.tracking, @turn.conversation, text) }
  end
end
