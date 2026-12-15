# frozen_string_literal: true

# Agentes listos — el mensaje final que manda el sistema, no la IA (2026-12-10). Lo usan «Atención a prospectos» y
# «Atención a clientes» (cada función dice sus mensajes con closing_template / closing?):
#   qualified   prospectos: al calificarlo (con citas, al agendar)   answers['closing_message']
#   handoff     pidió una persona, se molestó o lo pasa su área      answers['handoff_message']
#   discarded   prospectos: no califica                             answers['discard_message']
#   case        clientes: al levantar su caso (con el folio)        answers['case_message']
# Vacío = la IA se despide como antes.
#
# Variables: {{contacto}} (primer nombre; sin nombre se quita), {{agente}}, {{asesor}} (a quien quedó; con equipo,
# «un asesor»), {{cuando}} («en un momento», o «en cuanto abramos» fuera del horario de la bandeja), {{cita}} (la que se
# agendó) y {{folio}} (de la oportunidad o la cotización). La frase con una variable que no se pudo llenar se quita
# entera: nunca sale «Tu folio es .».
#
#   Motor2::Functions::ProspectClosing.new(function, 'qualified', conversation:, state:, booked: true, outcome: '…').text
#   → String | nil   (booked: se agendó en este turno; outcome: el de la plática, con «Oportunidad FOLIO»)
class Motor2::Functions::ProspectClosing
  TEAM = 'un asesor'
  NOW = 'en un momento'
  LATER = 'en cuanto abramos'
  VARIABLE = /\{\{\s*(\w+)\s*\}\}/

  KINDS = %w[qualified handoff discarded].freeze

  # Qué mensaje final toca en este turno (case_created: se levantó un caso en este turno).
  def self.kind_for(function, decision, booked:, sent:, case_created: false)
    return nil unless function.respond_to?(:closing?)
    return booked_kind(function, sent) if booked && function.closing_on_booking?

    decision_kind(function, decision&.first.to_s, sent: sent) || case_kind(function, case_created)
  end

  def self.case_kind(function, created) = ('case' if created && function.closing?('case'))

  def self.booked_kind(function, sent) = ('qualified' if !sent && function.closing?('qualified'))

  # Con citas, calificar no cierra (falta que elija horario): el mensaje va al agendar. El de calificado sale una sola vez
  # (2026-12-15: se repetía en cada mensaje).
  def self.decision_kind(function, kind, sent: false)
    return nil if kind == 'qualified' && (function.closing_on_booking? || sent)

    kind if KINDS.include?(kind) && function.closing?(kind)
  end

  def initialize(function, kind, conversation:, state:, **turn)
    @function = function
    @kind = kind.to_s
    @conversation = conversation
    @state = state.to_h
    @booked = turn[:booked] == true
    @outcome = turn[:outcome].to_s
  end

  def text
    template = @function.closing_template(@kind)
    return nil if template.blank?

    self.class.render(template, values, contact: @conversation&.contact, agent_name: @function.config.display_name)
  end

  # Lo que la IA escribió y ya dice el mensaje final: despedirse, «te atiende un asesor», «en un momento te escriben».
  # Se quita para que el cliente no reciba dos despedidas; lo demás (lo que contestó a su pregunta) se queda.
  FAREWELL = /\b(asesor|asesora|ejecutiv[oa]|alguien\s+del\s+equipo|(el|nuestro)\s+equipo|una\s+persona|en\s+un\s+momento|
              te\s+(ayudar[áa]|apoyar[áa])|
              (te|le)\s+(atiende|atender[áa]|escribe|escribir[áa]|contacta|contactar[áa]|comunic|paso|pas[ée]|llama|llamar[áa])|
              gracias\s+por|hasta\s+pronto|que\s+tengas|excelente\s+d[ií]a|buen\s+d[ií]a|seguimiento)/xi

  # Al levantar el caso, además, el folio (ya va en el mensaje final).
  CASE_SAID = /\bfolio\b|levant[ée]\s+(tu|su|el)\s+caso|caso\s+(qued[óo]|registrad)/i

  # Renglón por renglón (2026-12-15): antes se juntaba todo en un párrafo y se perdían las listas y los saltos de línea.
  def self.trim_reply(reply, kind = nil)
    lines = reply.to_s.strip.split("\n").filter_map do |line|
      next '' if line.strip.empty?

      sentences = line.rstrip.split(/(?<=[.!?])\s+/).grep_v(FAREWELL)
      sentences = sentences.grep_v(CASE_SAID) if kind.to_s == 'case'
      sentences.join(' ').presence
    end
    lines.join("\n").gsub(/\n{3,}/, "\n\n").strip
  end

  # La respuesta de la IA sin su despedida y, al final, el mensaje final.
  def self.join(reply, closing, kind = nil)
    return reply if closing.blank?

    [trim_reply(reply, kind), closing].compact_blank.join("\n\n")
  end

  # {{contacto}} y {{agente}} como la bienvenida; las demás, frase por frase.
  def self.render(template, values, contact: nil, agent_name: nil)
    text = Motor2::Welcome.render(template, contact: contact, agent_name: agent_name)
    text.split(/(?<=[.!?])\s+/).filter_map { |sentence| fill(sentence, values) }.join(' ').squish.presence
  end

  def self.fill(sentence, values)
    names = sentence.scan(VARIABLE).flatten.map(&:downcase)
    return nil if names.any? { |name| values[name].blank? }

    out = names.reduce(sentence) { |text, name| text.gsub(/\{\{\s*#{name}\s*\}\}/i, values[name].to_s) }
    out.sub(/\A\p{Ll}/, &:upcase)
  end

  private

  def values
    { 'asesor' => asesor, 'cuando' => cuando, 'cita' => cita, 'folio' => folio }
  end

  # Con cita y sin «pasarlo», quien atiende la cita; si no, a quien quedó asignado (o a quien se va a pasar).
  def asesor
    return appointment.to_h['with'].presence if @booked && !@function.qualify_handoff?

    assignee_name || handoff_name || (TEAM if someone_follows?)
  end

  # Sin persona ni equipo elegidos alguien igual lo atiende al pasarlo: «un asesor», para no dejar el mensaje en «Claro.».
  def someone_follows? = @kind == 'handoff' || (@kind == 'qualified' && @function.qualify_handoff?)

  def assignee_name = (@conversation&.reload&.assignee&.name unless @booked)

  def handoff_name
    target = @function.handoff_target
    user = @function.config.account.users.find_by(id: target[:user_id]) if target[:user_id].present?
    return user.name if user

    TEAM if target[:team_id].present? || @conversation&.team_id
  end

  def cuando
    inbox = @conversation&.inbox
    inbox.respond_to?(:out_of_office?) && inbox.out_of_office? ? LATER : NOW
  end

  def cita = (appointment&.dig('at') if @kind == 'qualified')

  # La última que sigue en pie (Motor2::Skills::AppointmentList; las de antes en state['appointment']).
  def appointment
    list = Array(@state['appointments']).reject { |a| a.to_h['cancelled'] }
    (list.last || @state['appointment']).to_h.presence
  end

  def folio = @outcome[/Oportunidad (\S+)/, 1] || @state['case_folio'].presence&.to_s || @state.dig('quote', 'folio')
end
