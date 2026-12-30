# Soporte · G1: el turno que se revisa: qué escribió el cliente, qué contestó el agente y con qué Entrenamiento.
#   Support::TurnReview::Turn.new(conversation, message_id: nil, about: 'no agenda')
# message_id puede ser el del cliente o la respuesta del agente que salió mal; sin él, el último del cliente.
class Support::TurnReview::Turn
  # Mensajes seguidos del cliente: una sola respuesta los contesta a todos.
  BURST = 10.minutes
  # Hasta cuándo, sin respuesta, un error guardado puede ser de este mensaje.
  ERROR_WINDOW = 15.minutes

  attr_reader :conversation, :incoming, :reply, :about

  def initialize(conversation, message_id: nil, about: nil)
    @conversation = conversation
    @about = about.to_s
    focus = messages.find_by(id: message_id) if message_id.present?
    @incoming = incoming_for(focus)
    @reply = ai?(focus) ? focus : find_reply
  end

  # Lo que la persona ya había escrito de este mensaje en otro lado (el 👎 del Probador).
  def add_about(text) = @about = [@about, text].compact_blank.join(' ')

  def account = @conversation.account

  # El que estaba cuando se contestó; uno de después no tuvo que ver.
  def tracking
    return @tracking if defined?(@tracking)

    all = ContactTracking.where(account_id: account.id, conversation_id: @conversation.id).order(created_at: :desc)
    @tracking = (all.find_by(created_at: ..ends_at) if @incoming) || all.first
  end

  def template
    @template ||= tracking&.tracking_template ||
                  Motor2::InboxRouter.principal(account.id, @conversation.inbox_id, contact: @conversation.contact)
  end

  def trace = @trace ||= @reply ? AgentTester::Trace.normalize(@reply.content_attributes.to_h) : {}

  def engine = trace['engine'] || (Motor2.on?(template) ? '2' : '1')

  # 1.0: el seguimiento guarda su propia copia, y con esa contesta.
  def prompt = (tracking&.raw_complementary_prompt.presence || template&.complementary_prompt).to_s

  def routes = @routes ||= ContactTrackings::RouteMap.parse(prompt).routes

  def route = routes.find { |each| each.name == trace.dig('ruta', 'nombre') }

  # Contestó sin un dato de sus fuentes: no encontró nada, o la búsqueda falló y no regresó nada.
  def without_data?
    return false if @reply.nil?
    return Array(trace['sources']).none? { |source| Array(source['found']).any? } if engine == '2'

    trace['seleccion'].to_h['ninguna'].present? || (trace['camino'] == 'conversacional' && route&.source?).present?
  end

  def starts_at = @incoming.created_at
  def ends_at = @reply ? @reply.created_at + 1.minute : starts_at + ERROR_WINDOW

  private

  def messages = @conversation.messages.reorder(nil)

  def ai?(message) = message.present? && message.outgoing? && Support::Checks::AiAgent.ai_reply?(message)

  def incoming_for(focus)
    return focus if focus&.incoming?

    scope = messages.where(message_type: :incoming)
    scope = scope.where('messages.id < ?', focus.id) if focus
    scope.order(id: :desc).first
  end

  def find_reply
    return unless @incoming

    found = messages.where(message_type: :outgoing, private: false).where('messages.id > ?', @incoming.id).order(:id).limit(20)
                    .find { |message| ai?(message) }
    found if found && same_burst?(found)
  end

  # Entre el mensaje y la respuesta pudo haber otros del cliente: la respuesta es de este si fueron seguidos.
  def same_burst?(reply)
    last = messages.where(message_type: :incoming).where('messages.id < ?', reply.id).order(id: :desc).first
    last.created_at - @incoming.created_at <= BURST
  end
end
