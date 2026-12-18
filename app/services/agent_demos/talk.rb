# frozen_string_literal: true

# Liga de prueba de un agente — la plática de un prospecto (AgentDemoChat):
#   - cada mensaje se guarda en una conversación de la bandeja «Pruebas de agentes» (AgentDemos::Inbox), que no manda
#     nada a ningún lado; el contacto es «Visitante de la demo» hasta que deja sus datos;
#   - el agente contesta con el mismo motor que el probador (Motor2::Probe): las citas y las oportunidades se simulan;
#   - si una persona del equipo contesta en esa conversación, el agente se calla y su mensaje le sale al prospecto en la
#     página (la página pregunta cada pocos segundos).
#
#   talk = AgentDemos::Talk.new(chat)
#   talk.say!(texto)   → { messages:, ended: nil | 'limit' | 'closed' | 'error' }
#   talk.messages(after: id)
#   talk.visitor!(name:, phone:)
class AgentDemos::Talk
  HISTORY = 30
  MAX_CHARS = 1500

  def initialize(chat)
    @chat = chat
    @link = chat.link
    @account = chat.account
  end

  def ended_reason
    return 'closed' unless @link.usable?
    return 'limit' if @chat.messages_count >= @link.max_messages

    nil
  end

  def say!(text)
    I18n.with_locale(locale) { say_in_locale!(text) }
  end

  def say_in_locale!(text)
    text = text.to_s.strip.first(MAX_CHARS)
    reason = ended_reason
    return { messages: messages, ended: reason } if reason || text.blank?

    incoming!(text)
    @chat.increment!(:messages_count) # rubocop:disable Rails/SkipsModelValidations
    error = human_took_over? ? nil : agent_reply!
    { messages: messages, ended: error ? 'error' : ended_reason }
  end

  # Lo que ve el prospecto: sus mensajes, los del agente y los de la persona que tomó la plática.
  def messages(after: nil)
    return [] unless @chat.conversation

    scope = @chat.conversation.messages.where(private: false, message_type: %i[incoming outgoing]).order(:id)
    scope = scope.where('messages.id > ?', after.to_i) if after.present?
    scope.last(HISTORY * 2).map { |message| message_json(message) }
  end

  # «Déjanos tu nombre y WhatsApp»: el contacto toma sus datos (si el teléfono ya es de otro contacto, va en una nota).
  def visitor!(name:, phone:)
    I18n.with_locale(locale) { save_visitor!(name, phone) }
  end

  def save_visitor!(name, phone)
    conversation!
    contact = @chat.contact
    name = name.to_s.strip.first(120)
    raw = phone.to_s.strip.first(40)
    phone = normalize_phone(raw)
    contact.name = name if name.present?
    contact.phone_number = phone if phone && !@account.contacts.where.not(id: contact.id).exists?(phone_number: phone)
    contact.save!
    note!(I18n.t('agent_demos.visitor_note', name: name.presence || '—', phone: phone || raw.presence || '—'))
    true
  end

  def human_took_over?
    return false unless @chat.conversation

    @chat.conversation.messages.where(message_type: :outgoing, private: false, sender_type: 'User')
         .where("COALESCE(#{AiFollowUp.message_attr_sql('ai_agent')}, '') <> 'true'").exists?
  end

  private

  def template = @link.tracking_template

  def locale = @account.locale.presence || I18n.default_locale

  def agent_reply!
    result = Motor2::Probe.new(template, messages: history, state: @chat.state.to_h).call
    return result[:error].presence || 'error' if result[:error] || result[:reply].blank?

    @chat.update!(state: result[:state].to_h)
    outgoing!(result[:reply], Array(result[:previews]))
    nil
  rescue StandardError => e
    Rails.logger.error("[AgentDemos] #{@link.id}: #{e.class} #{e.message}")
    'error'
  end

  def history
    @chat.conversation.messages.where(private: false, message_type: %i[incoming outgoing]).order(:id).last(HISTORY).filter_map do |message|
      next if message.content.blank?

      { role: message.incoming? ? 'user' : 'assistant', content: message.content.to_s }
    end
  end

  def incoming!(text)
    conversation = conversation!
    conversation.messages.create!(account: @account, inbox: conversation.inbox, message_type: :incoming,
                                  sender: @chat.contact, content: text)
  end

  def outgoing!(text, previews)
    files = previews.map { |preview| preview.to_h.stringify_keys.slice('name', 'url', 'image') }
    content = ([text] + files.map { |file| "📎 #{file['name']}" }).join("\n")
    message = Messages::MessageBuilder.new(Motor2::Delivery.sender(@account), @chat.conversation,
                                           { content: content, private: false,
                                             ai_agent: ContactTrackings::AgentIdentity.for(template) }).perform
    message.content_attributes[:demo_text] = text
    message.content_attributes[:demo_files] = files if files.any?
    message.save!
  end

  def note!(text)
    Messages::MessageBuilder.new(Motor2::Delivery.sender(@account), @chat.conversation,
                                 { message_type: 'outgoing', content: text, private: true }).perform
  end

  # La conversación (y su contacto) nacen con el primer mensaje.
  def conversation!
    return @chat.conversation if @chat.conversation

    inbox = AgentDemos::Inbox.for(@account, user: @link.created_by)
    contact = Alternates::Limits.inbound do
      @account.contacts.create!(name: I18n.t('agent_demos.visitor', link: @link.name).first(120),
                                additional_attributes: { 'agent_demo_link_id' => @link.id })
    end
    contact_inbox = ContactInbox.create!(contact: contact, inbox: inbox, source_id: SecureRandom.uuid)
    conversation = @account.conversations.create!(
      inbox: inbox, contact: contact, contact_inbox: contact_inbox, assignee: assignee(inbox),
      additional_attributes: { 'agent_demo_link_id' => @link.id, 'agent_demo_name' => @link.name }
    )
    conversation.update_labels([AgentDemos::Inbox::LABEL])
    @chat.update!(conversation: conversation, contact: contact)
    conversation
  end

  # Quien creó la liga, si todavía está en la cuenta: le llega el aviso de que un prospecto empezó a platicar.
  def assignee(inbox)
    user = @link.created_by
    user if user && inbox.members.exists?(id: user.id)
  end

  def message_json(message)
    attrs = message.content_attributes.to_h
    role = if message.incoming?
             'user'
           elsif attrs['ai_agent'].to_s == 'true'
             'agent'
           else
             'person'
           end
    { id: message.id, role: role, content: attrs['demo_text'].presence || message.content.to_s,
      files: Array(attrs['demo_files']), sender: role == 'person' ? message.sender&.available_name : nil,
      at: message.created_at.iso8601 }
  end

  # 10 dígitos → México (+52); con «+», tal cual; lo demás no se guarda como teléfono.
  def normalize_phone(raw)
    digits = raw.to_s.gsub(/[^\d+]/, '')
    return nil if digits.blank?
    return digits if digits.match?(/\A\+[1-9]\d{7,14}\z/)
    return "+52#{digits}" if digits.match?(/\A\d{10}\z/)

    nil
  end
end
