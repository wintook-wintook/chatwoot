# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) · Conseguir prospectos — antes de pasar al interesado o de darle horarios, sus
# preguntas (Motor2::Skills::Lead, 2026-12-17):
#   - al mostrar interés (lo dice claro, le_interesa o ver_horarios) empieza la secuencia; si ya lo había dicho todo en la plática, sigue;
#   - mientras contesta, las notas de la campaña se callan: «el próximo mes» contesta «¿para cuándo?», no es «más adelante»;
#   - con la última respuesta se pasa aunque el modelo no use la herramienta (Motor2::LeadChecks).
module Motor2::Skills::CampaignLead
  # Mientras contesta no se le ofrece posponer ni mandarle la información otra vez.
  HELD_TOOLS = %w[mas_adelante enviar_informacion reenviar_informacion].freeze

  # «Me interesa», o «sí» a nuestra pregunta. No: «no me interesa», «me interesa pero después».
  INTEREST = /(?<![[:word:]])(?:me|nos)\s+interesa/i
  NOT_NOW = /(?<![[:word:]])no\s+(?:me|nos)\s+interesa|\b(?:despu[eé]s|luego|m[aá]s\s+adelante|otro\s+d[ií]a|por\s+(?:ahora|el\s+momento))\b/i
  ASKED = /¿[^?]*(?:interesa|gustar[ií]a|agend|quieres|quiere)[^?]*\?\W*\z/i

  # Lo dijo claro: las preguntas empiezan ya, sin esperar a que el modelo use la herramienta (con cita, primero le
  # preguntaba qué día).
  def prepare(history)
    @history = history
    super
    lead_gate if state['lead'].nil? && !info_first? && said_interested?
  end

  def tools
    return super unless asking?

    super.reject { |tool| HELD_TOOLS.include?(name_of(tool)) || (name_of(tool) == 'le_interesa' && !lead_skill.complete?) }
  end

  def turn_note
    return super if @turn.attempt?
    return '' if asking?

    [super, @lead_note].compact_blank.join(' ')
  end

  def required_question = super || @first_question

  # Por correo, las preguntas van juntas: si la IA no las puso, se agregan.
  def polish(reply)
    missing = Array(@mail_questions).reject { |ask| Motor2::Skills::Qualify.asks?(reply, ask) }
    return super if missing.empty? || reply.to_s.strip.empty?

    super("#{reply.rstrip}\n\nPara atenderte mejor, cuéntame:\n#{missing.each_with_index.map { |ask, i| "#{i + 1}. #{ask}" }.join("\n")}")
  end

  # nil: puede seguir (sin preguntas, o ya las contestó). Si no, lo que la IA tiene que hacer en este turno.
  # También la consulta Motor2::Skills::Appointments antes de dar horarios.
  def lead_gate
    return nil if @turn.attempt? || function.try(:lead_questions).blank? || state['lead'] == 'done'
    return lead_question if asking?

    @asked_now || (@asked_now = start_lead)
  end

  # Con todo contestado (Motor2::LeadChecks): se pasa sin esperar a que el modelo llame la herramienta.
  def pass_lead!
    finish_lead
    interested('')
  end

  private

  def info_first? = content? && !state['content_sent'] && !wants_it?

  def said_interested?
    last = Array(@history).last.to_h
    text = last[:role].to_s == 'user' ? last[:content].to_s : ''
    return false if text.match?(NOT_NOW)

    ours = Array(@history).reverse.find { |message| message[:role].to_s == 'assistant' }.to_h[:content].to_s
    text.match?(INTEREST) || (text.match?(Motor2::CampaignIntent::YES) && ours.match?(ASKED))
  end

  def lead_skill = @turn.find_skill('lead')

  # En el turno en que empieza todavía no está entre las habilidades: lleva las preguntas start_lead.
  def asking? = state['lead'] == 'asking' && lead_skill.present?

  def lead_question = lead_skill.complete? ? finish_lead : ask_first(lead_skill.pending_list)

  def finish_lead
    state['lead'] = 'done'
    nil
  end

  def start_lead
    missing = Motor2::Skills::Lead.new(@turn).start(Array(@history))
    return finish_lead if missing.empty?

    state['lead'] = 'asking'
    trace.event(:campana, 'Le interesa: le hace las preguntas')
    mark_interested if @turn.tracking && !test?
    ask_first(missing)
  end

  # Cuenta como interesado desde que lo dijo, aunque no termine las preguntas (Resultados, TrackingCampaigns::QuietLeads).
  def mark_interested
    tracking = @turn.tracking
    @turn.after_send do
      tracking.update_columns(prospect_stage: 'interested', interested_at: tracking.interested_at || Time.current, outcome: nil, # rubocop:disable Rails/SkipsModelValidations
                              updated_at: Time.current)
    end
  end

  def ask_first(missing)
    asks = missing.pluck(:ask)
    mail = Motor2::Skills::Lead.new(@turn).email?
    mail ? @mail_questions = asks : @first_question = asks.first
    what = mail ? "con estas preguntas juntas y numeradas: #{asks.map { |a| "«#{a}»" }.join(', ')}" : "con esta pregunta, tal cual: «#{asks.first}»"
    @lead_note = 'Ya dijo que le interesa. Si preguntó algo, contéstalo; si no, dile con gusto en una frase corta (sin prometer que ya ' \
                 "lo contactan, ni preguntarle el día, ni dar horarios). Termina #{what}"
    { ok: true, nota: @lead_note }
  end

  # Le interesa: primero sus preguntas; al pasarlo, van en el resumen.
  def interested(summary)
    gate = lead_gate
    return gate if gate

    text = TrackingCampaigns::LeadOpportunity.answers_text(function.try(:lead_questions).present? ? state['answers'] : nil)
    super([summary.presence, text.presence].compact.join("\n").first(500))
  end
end
