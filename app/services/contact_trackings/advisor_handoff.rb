# frozen_string_literal: true

# ================================================================================
# @pasar_asesor — EL CLIENTE PIDE HABLAR CON UNA PERSONA (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# «Pásame con un encargado» no tenía a dónde ir: el agente contestaba «un asesor te contactará»
# y agregaba «¿Qué tipo necesitas?», sin avisarle a nadie. Con un @ruta que lleve @pasar_asesor:
#
#   @ruta(asesor #humano: quiere hablar con una persona, pásame con un encargado, un asesor): - -> @pasar_asesor
#
#   · contesta (la sección [ASESOR] del prompt, o el texto de siempre)
#   · deja una nota privada con lo que pidió y sus casos abiertos
#   · avisa a quien tiene asignada la conversación (sin asignado: al primer administrador)
#   · el agente SIGUE contestando las demás preguntas (04/12/2026, pedido del usuario: callarlo
#     dejaba sin respuesta «¿cuántos camiones tienes?»). Si lo vuelve a pedir sin que la
#     conversación se haya resuelto, se le dice que ya se avisó y se vuelve a avisar (con su mensaje).
#
# Solo actúa en los agentes que escriben @pasar_asesor: los demás no cambian.
# ================================================================================
class ContactTrackings::AdvisorHandoff
  DIRECTIVE_RE = /@pasar_asesor\b/i
  KEY = 'asesor_solicitado_at'
  DEFAULT_TEXT = 'Listo, ya le avisé a un asesor de nuestro equipo; te contesta por aquí en cuanto pueda.'
  AGAIN_TEXT = 'Ya le avisé a un asesor y le volví a pasar tu mensaje; te escribe por aquí en cuanto pueda. ' \
               'Mientras, si tienes otra duda, aquí sigo.'
  SECTION_RE = /^[ \t]*\[[ \t]*ASESOR[ \t]*\][ \t]*\n(.*?)(?=^[ \t]*\[[^\]\n]+\]|\z)/mi

  def self.route?(escalation)
    escalation.to_s.match?(DIRECTIVE_RE)
  end

  def self.in_prompt?(tracking)
    tracking&.complementary_prompt.to_s.match?(DIRECTIVE_RE)
  end

  # Ya pidió asesor y la conversación no se ha resuelto desde entonces.
  def self.pending?(conversation)
    desde = conversation&.additional_attributes.to_h[KEY]
    return false if desde.blank?

    !ReportingEvent.where(conversation_id: conversation.id, name: 'conversation_resolved')
                   .exists?(['created_at > ?', Time.zone.parse(desde)])
  end

  def initialize(tracking:, message:, bot_user:)
    @tracking = tracking
    @message = message
    @conversation = message.conversation
    @bot_user = bot_user
  end

  # El texto para el cliente (lo manda quien llama, con el envío de siempre).
  def call
    @again = self.class.pending?(@conversation)
    @conversation.update!(additional_attributes: @conversation.additional_attributes.to_h.merge(KEY => Time.current.iso8601))
    note
    notify
    reply_text
  end

  private

  def reply_text
    return AGAIN_TEXT if @again

    @tracking.complementary_prompt.to_s[SECTION_RE, 1].to_s.strip.presence || DEFAULT_TEXT
  end

  def open_case_folios
    casos = @conversation.case_tickets.where.not(status: CaseTicket::CLOSED_STATUSES).order(:created_at, :id)
    casos.map { |caso| caso.folio.presence || caso.id }
  end

  def note
    casos = open_case_folios
    texto = "🙋 El cliente #{@again ? 'insiste en' : 'pidió'} hablar con un asesor: «#{@message.content.to_s.truncate(200)}»."
    texto += " Casos abiertos: #{casos.join(', ')}." if casos.any?
    Messages::MessageBuilder.new(@bot_user, @conversation, { message_type: 'outgoing', content: texto, private: true }).perform
  end

  def notify
    asignado = @conversation.assignee || @conversation.account.administrators.first
    return if asignado.nil?

    @conversation.update!(assignee_id: asignado.id) if @conversation.assignee_id.nil?
    Notification.create!(account: @conversation.account, user: asignado, notification_type: 'conversation_assignment',
                         primary_actor: @conversation, secondary_actor: @message)
  rescue StandardError => e
    Rails.logger.error "[AdvisorHandoff] ❌ No se pudo avisar: #{e.message}"
  end
end
