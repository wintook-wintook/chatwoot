# Soporte · diagnóstico de una conversación (docs/soporte_diagnostico_conversacion_plan.md): los últimos mensajes como los
# vería una persona de soporte, para encontrar el que el usuario señala: quién lo mandó (cliente, persona del equipo,
# agente IA, campaña, automatización), cuándo, si salió y qué error dio.
#   Support::ConversationLog.new(conversation, zone:).call(message_id: nil) → [{ id:, cuando:, de:, texto:, … }]
# Con message_id (la liga «copiar enlace del mensaje») trae los de alrededor. Quién puede verla lo decide quien llama
# (Support::Checks::Conversation). Privacidad: el cliente es «cliente», sin correos ni teléfonos, y esto NO se guarda en la
# revisión (SupportSession) ni en el caso.
class Support::ConversationLog
  LAST = 20
  AROUND = 8
  TEXT_MAX = 300
  EMAIL = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/
  PHONE = /\+?\d(?:[\s().-]?\d){8,}/
  STATUS = { 'sent' => 'enviado', 'delivered' => 'entregado', 'read' => 'leído', 'failed' => 'NO SALIÓ', 'progress' => 'enviándose' }.freeze

  def self.mask(text) = text.to_s.gsub(EMAIL, '[correo]').gsub(PHONE, '[número]')

  def initialize(conversation, zone: Time.zone)
    @conversation = conversation
    @zone = zone
  end

  def call(message_id: nil)
    messages = window(message_id)
    @deliveries = TrackingDelivery.where(message_id: messages.map(&:id)).includes(:tracking_campaign).index_by(&:message_id)
    messages.map { |message| line(message).merge(message.id == message_id.to_i ? { senalado: true } : {}) }
  end

  # Quién lo mandó, por lo que dejó cada función en el mensaje.
  def author(message)
    return 'cliente' if message.incoming?
    return 'evento del sistema' if message.activity?

    attrs = message.content_attributes.to_h
    campaign = @deliveries.to_h[message.id]&.tracking_campaign
    return "campaña «#{campaign.name}»" if campaign

    ai_agent(attrs) || automation(attrs) || person(message, attrs)
  end

  private

  def all = @conversation.messages.reorder(nil)

  def window(message_id)
    focus = message_id.present? ? all.find_by(id: message_id) : nil
    return all.order(id: :desc).limit(LAST).to_a.reverse unless focus

    all.where(id: ..focus.id).order(id: :desc).limit(AROUND + 1).to_a.reverse + all.where('messages.id > ?', focus.id).order(:id).limit(AROUND).to_a
  end

  def ai_agent(attrs)
    return unless ai?(attrs)

    ['agente IA', attrs['ai_agent_name'].presence && "«#{attrs['ai_agent_name']}»"].compact.join(' ')
  end

  def ai?(attrs)
    attrs['ai_agent'].to_s == 'true' || attrs['sentiment_auto_reply'].to_s == 'true' || attrs['motor2'].present? || attrs['traza'].present?
  end

  def automation(attrs)
    return if attrs['automation_rule_id'].blank?

    rule = @conversation.account.automation_rules.find_by(id: attrs['automation_rule_id'])
    rule ? "automatización «#{rule.name}»" : 'una automatización que ya no existe'
  end

  def person(message, attrs)
    return "#{message.sender.name} (equipo)" if message.sender.is_a?(User)
    return 'un sistema externo o la app del canal' if attrs['external_created_via'].present? || attrs['external_created'].present?

    message.template? ? 'mensaje automático de la bandeja' : 'el sistema'
  end

  def line(message)
    { id: message.id, cuando: message.created_at.in_time_zone(@zone).strftime('%d/%m %H:%M'), de: author(message),
      nota_interna: message.private? || nil, texto: self.class.mask(message.content.to_s.squish).truncate(TEXT_MAX).presence,
      adjuntos: message.attachments.map(&:file_type).presence,
      estado: (STATUS[message.status] if message.outgoing? && !message.private?), error: error(message) }.compact
  end

  def error(message)
    return unless message.failed?

    found = Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(@conversation.inbox), error: message.external_error)
    [found.title, found.detail, found.action].compact_blank.join(' · ')
  end
end
