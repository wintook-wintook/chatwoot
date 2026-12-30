class ConversationReplyMailer < ApplicationMailer
  include ConversationReplyMailerHelper
  include ConversationReplyMailerAttachments
  include ConversationReplyMailerCampaign # después: dice si los archivos van solo adjuntos (#plain_files?)
  default from: ENV.fetch('MAILER_SENDER_EMAIL', 'Chatwoot <accounts@chatwoot.com>')
  layout :choose_layout

  def reply_with_summary(conversation, last_queued_id)
    return unless smtp_config_set_or_development?

    init_conversation_attributes(conversation)
    return if conversation_already_viewed?

    recap_messages = @conversation.messages.chat.where('id < ?', last_queued_id).last(10)
    new_messages = @conversation.messages.chat.where('id >= ?', last_queued_id)
    @messages = recap_messages + new_messages
    @messages = @messages.select(&:email_reply_summarizable?)
    prepare_mail(true)
  end

  def reply_without_summary(conversation, last_queued_id)
    return unless smtp_config_set_or_development?

    init_conversation_attributes(conversation)
    return if conversation_already_viewed?

    @messages = @conversation.messages.chat.where(message_type: [:outgoing, :template]).where('id >= ?', last_queued_id)
    @messages = @messages.reject { |m| m.template? && !m.input_csat? }
    return false if @messages.count.zero?

    attach_message_files(@messages)
    prepare_mail(false)
  end

  # C0 (docs/dali_terceros_y_correo_plan.md §3): con el SMTP propio de la bandeja (o su Google / Microsoft) sale aunque el sistema no
  # tenga el suyo. Sin ninguno no hay correo, y EmailReplyWorker marca el mensaje como fallido.
  def email_reply(message)
    init_conversation_attributes(message.conversation)
    return unless own_smtp? || smtp_config_set_or_development?

    @message = message
    # Un toque de campaña llega como correo nuevo: no cita el mensaje anterior (ver #campaign_touch?).
    @previous_message = @conversation.messages.chat.where.not(id: message).last unless campaign_touch?
    # Y sus bloques «Botón» llegan como botón, no como liga (TrackingCampaigns::EmailButtons).
    @campaign_touch = campaign_touch?
    @body_html = campaign_html
    attach_message_files([message])
    reply_mail_object = prepare_mail(true)
    message.update(source_id: reply_mail_object.message_id)
  end

  def conversation_transcript(conversation, to_email)
    return unless smtp_config_set_or_development?

    init_conversation_attributes(conversation)

    @messages = @conversation.messages.chat.select(&:conversation_transcriptable?)

    Rails.logger.info("Email sent from #{from_email_with_name} \
      to #{to_email} with subject #{@conversation.display_id} \
      #{I18n.t('conversations.reply.transcript_subject')} ")
    mail({
           to: to_email,
           from: from_email_with_name,
           subject: "[##{@conversation.display_id}] #{I18n.t('conversations.reply.transcript_subject')}"
         })
  end

  private

  # El servidor rechazó la dirección: que el mensaje quede como fallido, no como enviado.
  def handle_smtp_exceptions(error)
    raise error if action_name == 'email_reply'

    super
  end

  def init_conversation_attributes(conversation)
    @conversation = conversation
    @account = @conversation.account
    @contact = @conversation.contact
    @agent = @conversation.assignee
    @inbox = @conversation.inbox
    @channel = @inbox.channel
  end

  def should_use_conversation_email_address?
    @inbox.inbox_type == 'Email' || inbound_email_enabled?
  end

  def conversation_already_viewed?
    # whether contact already saw the message on widget
    return unless @conversation.contact_last_seen_at
    return unless last_outgoing_message&.created_at

    @conversation.contact_last_seen_at > last_outgoing_message&.created_at
  end

  def last_outgoing_message
    @conversation.messages.chat.where.not(message_type: :incoming)&.last
  end

  def sender_name(sender_email)
    if @inbox.friendly? && custom_sender_name.present?
      I18n.t('conversations.reply.email.header.friendly_name', sender_name: custom_sender_name, business_name: business_name,
                                                               from_email: sender_email)
    else
      I18n.t('conversations.reply.email.header.professional_name', business_name: business_name, from_email: sender_email)
    end
  end

  def current_message
    @message || @conversation.messages.outgoing.last
  end

  # Un Agente IA (ContactTrackings::AgentIdentity) firma con su nombre («Andrés de Marketing»), no con el usuario con
  # que se guarda; sin nombre, sale solo el negocio.
  def custom_sender_name
    message = current_message
    return message.sender_name if ai_agent_message?(message)

    message&.sender&.available_name || @agent&.available_name || 'Notifications'
  end

  def ai_agent_message?(message) = message.present? && message.content_attributes.to_h.with_indifferent_access[:ai_agent].present?

  def business_name
    @inbox.business_name || @inbox.name
  end

  def from_email
    should_use_conversation_email_address? ? parse_email(@account.support_email) : parse_email(inbox_from_email_address)
  end

  def mail_subject
    own = @message.content_attributes.to_h.with_indifferent_access[:campaign_subject] if campaign_touch?
    return own if own.present?

    subject = @conversation.additional_attributes['mail_subject']
    return "[##{@conversation.display_id}] #{I18n.t('conversations.reply.email_subject')}" if subject.nil?

    chat_count = @conversation.messages.chat.count
    if chat_count > 1 && !campaign_touch?
      "Re: #{subject}"
    else
      subject
    end
  end

  def reply_email
    if should_use_conversation_email_address?
      sender_name("reply+#{@conversation.uuid}@#{@account.inbound_email_domain}")
    else
      @inbox.email_address || @agent&.email
    end
  end

  def from_email_with_name
    sender_name(from_email)
  end

  def channel_email_with_name
    sender_name(@channel.email)
  end

  def parse_email(email_string)
    Mail::Address.new(email_string).address
  end

  def inbox_from_email_address
    return @inbox.email_address if @inbox.email_address

    @account.support_email
  end

  def custom_message_id
    last_message = @message || @messages&.last

    "<conversation/#{@conversation.uuid}/messages/#{last_message&.id}@#{channel_email_domain}>"
  end

  # Toque de campaña (Messages::MessageBuilder#mark_campaign_touch): cada envío llega como correo independiente en la
  # bandeja del contacto, sin agruparse en hilo. Cuando el contacto contesta, la respuesta sí va en el hilo.
  def campaign_touch?
    @message.present? && @message.content_attributes.to_h.with_indifferent_access[:campaign_touch].present?
  end

  def in_reply_to_email
    return if campaign_touch?

    conversation_reply_email_id || "<account/#{@account.id}/conversation/#{@conversation.uuid}@#{channel_email_domain}>"
  end

  def conversation_reply_email_id
    content_attributes = @conversation.messages.incoming.last&.content_attributes

    if content_attributes && content_attributes['email'] && content_attributes['email']['message_id']
      return "<#{content_attributes['email']['message_id']}>"
    end

    nil
  end

  def cc_bcc_emails
    content_attributes = @conversation.messages.outgoing.last&.content_attributes

    return [] unless content_attributes
    return [] unless content_attributes[:cc_emails] || content_attributes[:bcc_emails]

    [content_attributes[:cc_emails], content_attributes[:bcc_emails]]
  end

  def to_emails_from_content_attributes
    content_attributes = @conversation.messages.outgoing.last&.content_attributes

    return [] unless content_attributes
    return [] unless content_attributes[:to_emails]

    content_attributes[:to_emails]
  end

  def to_emails
    # if there is no to_emails from content_attributes, send it to @contact&.email
    to_emails_from_content_attributes.presence || [@contact&.email]
  end

  def inbound_email_enabled?
    @inbound_email_enabled ||= @account.feature_enabled?('inbound_emails') && @account.inbound_email_domain
                                                                                      .present? && @account.support_email.present?
  end

  def choose_layout
    return false if action_name == 'reply_without_summary' || action_name == 'email_reply'

    'mailer/base'
  end
end
