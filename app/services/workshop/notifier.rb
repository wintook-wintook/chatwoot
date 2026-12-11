# Plan-Servicio-Taller-Equipos T5 — los avisos al cliente de su orden de taller, con las palabras de su tipo de equipo
# («Recibimos tu montacargas ECO-12»), por su conversación más reciente:
#   received       al recibir el equipo (folio y liga para seguirlo)
#   authorization  diagnóstico listo: la cotización para autorizar
#   part_arrived   llegó la refacción que se esperaba
#   ready          listo para entregar (con el total)
# En WhatsApp, con la ventana de 24 h cerrada solo sale con la plantilla del tipo de caso (field_settings
# 'notice_template': su variable lleva el texto); sin plantilla queda una nota en la orden para avisar a mano.
# Cada aviso deja su nota en la orden. Nunca rompe lo que lo llamó.
# «Taller de uso interno» (capacidad :workshop_internal): si la orden es de una organización de uso interno (tu
# empresa), no se le avisa a nadie: solo queda la nota «Uso interno».
#
#   Workshop::Notifier.new(order, actor: user).notify(:received) → :sent | :template | :pending | :no_conversation
class Workshop::Notifier
  EVENTS = %w[received authorization part_arrived ready].freeze

  # La orden es de tu empresa y el taller de uso interno está prendido: sin avisos, encuesta ni cotización al cliente.
  def self.internal?(order)
    order.account.capability?(:workshop_internal) && order.organization_id.present? &&
      order.account.internal_org_ids.include?(order.organization_id)
  end

  def initialize(order, actor: nil)
    @order = order
    @actor = actor
  end

  def notify(event, **extra)
    event = event.to_s
    return unless EVENTS.include?(event)

    I18n.with_locale(@order.account.locale.presence || I18n.default_locale) do
      text = I18n.t("workshop.notices.#{event}", **params.merge(extra))
      result = self.class.internal?(@order) ? :internal : deliver(text)
      note(event, result, text)
      result
    end
  rescue StandardError => e
    Rails.logger.error("[Workshop::Notifier] orden #{@order.id} #{event}: #{e.message}")
    nil
  end

  def self.portal_url(order) = Field::Messages.portal_url(order)

  private

  def params
    { name: @order.notify_contact&.name.to_s.split.first.to_s, folio: @order.folio, equipment: equipment_word,
      identifier: @order.customer_asset&.identifier.to_s, url: self.class.portal_url(@order), promised: promised,
      total: money(@order.work_order_items.sum { |i| i.quantity.to_d * i.unit_cost.to_d }) }
  end

  # «montacargas», o el nombre del equipo sin tipo.
  def equipment_word
    asset = @order.customer_asset
    (asset&.equipment_type&.name || asset&.name || I18n.t('workshop.equipment')).downcase
  end

  def promised
    @order.due_at ? I18n.l(@order.due_at.in_time_zone(zone), format: '%d/%m %H:%M') : '—'
  end

  def deliver(text)
    conversation = customer_conversation
    return :no_conversation unless conversation
    return send_text(conversation, text) if Motor2::LateMessage.window_open?(conversation)

    template = @order.case_type&.field_settings.to_h['notice_template'].presence
    template ? send_template(conversation, template, text) : :pending
  end

  def customer_conversation
    return @order.conversation if @order.conversation&.can_reply?

    who = @order.notify_contact # sin contacto, el principal de su organización (2026-12-07)
    return if who.nil?

    @order.account.conversations.where(contact_id: who.id).order(last_activity_at: :desc).find(&:can_reply?)
  end

  def send_text(conversation, text)
    Messages::MessageBuilder.new(sender, conversation, { content: text, message_type: 'outgoing' }).perform
    :sent
  end

  def send_template(conversation, name, text)
    templates = AiFollowUps::Templates.new(conversation)
    template = templates.find(name)
    return :pending unless template

    values = Motor2::TemplateFiller.new(account: @order.account).call(body: template[:body], variables: template[:variables],
                                                                      facts: { 'mensaje' => text, 'cliente' => @order.notify_contact&.name })
    filled = templates.fill(template[:name], template[:language], values)
    return :pending if filled[:error]

    Messages::MessageBuilder.new(sender, conversation, { content: filled[:content], template_params: filled[:template_params],
                                                         private: false }).perform
    :template
  end

  def note(event, result, text)
    content = I18n.t("workshop.notes.#{result}", event: I18n.t("workshop.events.#{event}"), text: text)
    @order.case_events.create!(account: @order.account, event_type: :internal_note, origin: @actor ? :agent : :system,
                               actor: @actor, payload: { field: 'workshop_notice', event: event, result: result.to_s, content: content })
  end

  def sender = @actor || @order.assignee || Motor2::Delivery.sender(@order.account)

  def zone = Time.zone

  def money(value) = ActiveSupport::NumberHelper.number_to_currency(value, unit: '$', precision: 2)
end
