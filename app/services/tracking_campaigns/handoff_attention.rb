# frozen_string_literal: true

# ================================================================================
# prospeccion P2b — EL VENDEDOR ENTRÓ: LA IA SE CALLA (§10.9)
# ================================================================================
# «Atendido» = después de la entrega, una persona del equipo le escribió al cliente
# (saliente público de un User, sin marcas de bot —la regla de ConversationEvidence— y
# que no sea un toque del seguimiento) o movió la tarjeta a mano a otra columna.
#
# Al atender: handoff_attended_at, el seguimiento pasa a «objetivo cumplido» (cancela sus
# toques) y queda nota de actividad. Desde ahí la conversación es del vendedor:
# ContactTrackingResponseAnalyzerJob no contesta ni escala a BotSeller (seller_owns?).
#
# Lo revisan HandoffAttendedJob (unos segundos después del mensaje o del movimiento: la
# marca de bot se guarda justo DESPUÉS de crear el mensaje) y HandoffSweepJob (cada 10 min).
# ================================================================================
module TrackingCampaigns::HandoffAttention
  BOT_MARKS = ContactTrackings::Assistant::ConversationEvidence::BOT_MARKS

  module_function

  def pending
    ContactTracking.where.not(handed_off_at: nil).where(handoff_attended_at: nil).where.not(conversation_id: nil)
  end

  def pending?(conversation_id)
    pending.exists?(conversation_id: conversation_id)
  end

  # since: solo lo atendido desde entonces. Motor2::Reply pasa cuándo empezó su seguimiento: que una persona atendiera
  # a ese contacto en una campaña pasada no calla a la de hoy (2026-12-18).
  def seller_owns?(conversation, since: nil)
    scope = ContactTracking.where(conversation_id: conversation.id).where.not(handoff_attended_at: nil)
    scope = scope.where(handoff_attended_at: since..) if since
    scope.exists?
  end

  # true si ya lo atendieron (y se marcó).
  def check(tracking)
    at = attended_at(tracking)
    return false unless at

    tracking.update_columns(handoff_attended_at: at) # rubocop:disable Rails/SkipsModelValidations
    tracking.mark_objective_met!
    note(tracking)
    true
  end

  def attended_at(tracking)
    [first_human_message(tracking), first_manual_move(tracking)].compact.min
  end

  # 2026-12-17: lo que manda la IA o cualquier campaña (ai_agent, campaign_touch) tampoco es una persona. Antes el toque
  # de OTRA campaña a la misma conversación contaba como «Kareli atendió al interesado» y la IA dejaba de contestar.
  AI_MARKS = %w[ai_agent campaign_touch].freeze

  def first_human_message(tracking)
    trackings = ContactTracking.where(conversation_id: tracking.conversation_id).select(:id)
    touches = TrackingDelivery.where(contact_tracking_id: trackings).where.not(message_id: nil).select(:message_id)
    tracking.conversation.messages.outgoing.where(private: false, sender_type: 'User')
            .where('messages.created_at > ?', tracking.handed_off_at).where.not(id: touches).order(:created_at)
            .detect { |message| human?(message) }&.created_at
  end

  def human?(message)
    attributes = message.content_attributes.to_h
    !attributes.keys.map(&:to_s).intersect?(BOT_MARKS) && AI_MARKS.none? { |key| attributes[key] || attributes[key.to_sym] }
  end

  # La entrega misma mueve la tarjeta a la columna de entrega: esa no cuenta.
  def first_manual_move(tracking)
    KanbanMove.where(conversation_id: tracking.conversation_id, source: 'manual').where.not(user_id: nil)
              .where('created_at > ?', tracking.handed_off_at)
              .where.not(to_process_id: tracking.tracking_campaign&.handoff_column_id)
              .minimum(:created_at)
  end

  def note(tracking)
    conversation = tracking.conversation
    # En el idioma de la cuenta (corre en un job: sin esto salía en inglés).
    content = I18n.with_locale(conversation.account.locale.presence || I18n.default_locale) do
      seller = conversation.assignee&.name || I18n.t('tracking_campaigns.hand_off.someone')
      I18n.t('tracking_campaigns.hand_off.attended', seller: seller)
    end
    conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
                                  content: content)
  end
end
