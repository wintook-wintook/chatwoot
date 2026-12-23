# Soporte eficiente · Test del canal (docs/soporte_eficiente_plan.md): prueba de ida y vuelta de una bandeja.
#   .kind(inbox)       whatsapp, email, telegram…; nil si no se puede probar (API, interno, Twitter)
#   .prepare(inbox:, user:)  la prueba lista para empezar: NO manda nada
#   #start!            la persona presionó «Empezar»
#   #advance!          busca lo que llegó, contesta y revisa si salió; se llama mientras la pantalla espera
#   #cancel!
# Solo se escribe a la persona que hace la prueba: a su correo, o en la conversación donde ella mandó la clave.
class Support::ChannelTester
  class Refused < StandardError; end

  KINDS = { 'Channel::Email' => 'email', 'Channel::Whatsapp' => 'whatsapp', 'Channel::Telegram' => 'telegram',
            'Channel::FacebookPage' => 'facebook', 'Channel::Instagram' => 'instagram', 'Channel::Sms' => 'sms',
            'Channel::Line' => 'line', 'Channel::Tiktok' => 'tiktok', 'Channel::WebWidget' => 'web' }.freeze
  RECEIPTS = %w[whatsapp sms].freeze # avisan después si llegó o falló
  RECEIPT_WAIT = 45.seconds
  SEND_WAIT = 3.minutes
  REPLY_WITHIN = 1.hour # si nadie esperó la prueba, ya no se contesta
  PER_HOUR = 5

  def self.kind(inbox)
    return inbox.channel.whatsapp? ? 'whatsapp' : 'sms' if inbox.channel_type == 'Channel::TwilioSms'

    KINDS[inbox.channel_type]
  end

  def self.prepare(inbox:, user:)
    own_email = user.email.present? && !user.email.casecmp?(inbox.channel.try(:email).to_s)
    mode = kind(inbox) == 'email' && own_email ? 'send_first' : 'receive_first'
    ChannelTest.create!(account: inbox.account, inbox: inbox, user: user, mode: mode, code: "DALI-#{SecureRandom.random_number(1000..9999)}")
  end

  def initialize(test)
    @test = test
    @inbox = test.inbox
    @kind = self.class.kind(@inbox)
  end

  def start!
    @test.with_lock do
      raise Refused, t(:already) unless @test.ready?
      raise Refused, t(:too_many) if over_limit?

      ChannelTest.where(inbox_id: @inbox.id, user_id: @test.user_id, status: 'running').find_each { |old| old.update!(status: 'cancelled') }
      @test.update!(status: 'running', started_at: Time.current)
      send_to_own_email if @test.mode == 'send_first'
    end
  end

  # true si con esta vuelta terminó.
  def advance!
    @test.with_lock do
      next false unless @test.running?

      look_for_inbound
      check_sent
      @test.receive_status = 'missed' if @test.receive_status == 'pending' && Time.current > @test.deadline
      @test.send_status = 'skipped' if @test.receive_status == 'missed' && @test.send_status == 'pending'
      @test.assign_attributes(status: 'done', finished_at: Time.current) if resolved?
      @test.save!
      @test.status == 'done'
    end
  end

  def cancel! = @test.with_lock { @test.update!(status: 'cancelled', finished_at: Time.current) if @test.ready? || @test.running? }

  private

  def t(key, **) = I18n.t("portal_community.chat.channel_test.#{key}", **)

  def over_limit?
    PortalCommunity::Limiter.exceeded?("channel_test:#{@test.user_id}", max: PER_HOUR, period: 1.hour)
  end

  def send_to_own_email
    user = @test.user
    contact_inbox = ContactInboxWithContactBuilder.new(inbox: @inbox, source_id: user.email,
                                                       contact_attributes: { name: user.name, email: user.email }).perform
    conversation = Conversation.create!(account_id: @inbox.account_id, inbox_id: @inbox.id, contact_id: contact_inbox.contact_id,
                                        contact_inbox_id: contact_inbox.id, assignee_id: user.id,
                                        additional_attributes: { mail_subject: t(:subject, code: @test.code) })
    deliver(conversation, t(:email_body, inbox: @inbox.name, code: @test.code))
  end

  def deliver(conversation, content)
    message = conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
                                            sender: @test.user, content: content)
    @test.update!(conversation: conversation, outbound_message: message, send_status: 'sending', sent_at: Time.current)
  end

  # La clave en el texto o en el asunto; en correo también vale contestar el de la prueba.
  def look_for_inbound
    return unless @test.receive_status == 'pending'

    found = Message.where(account_id: @test.account_id, inbox_id: @inbox.id, message_type: :incoming, created_at: @test.started_at..@test.deadline)
                   .where('messages.conversation_id = :chat OR messages.content ILIKE :code OR messages.content_attributes::text ILIKE :code',
                          chat: @test.conversation_id, code: "%#{@test.code}%").reorder(:id).first
    return unless found

    @test.update!(receive_status: 'received', inbound_message: found)
    answer(found) if @test.send_status == 'pending'
  end

  def answer(found)
    return @test.send_status = 'skipped' if found.created_at < REPLY_WITHIN.ago

    deliver(found.conversation, t(:reply_body, inbox: @inbox.name, code: @test.code))
  end

  def check_sent
    return unless %w[sending accepted].include?(@test.send_status)

    message = @test.outbound_message
    read_status(message) if message
    @test.send_status = 'unconfirmed' if @test.send_status == 'sending' && @test.sent_at < SEND_WAIT.ago
  end

  def read_status(message)
    return failed(message) if message.failed?
    return @test.send_status = 'delivered' if message.delivered? || message.read?

    @test.send_status = 'accepted' if accepted?(message)
  end

  # El proveedor devolvió su identificador; el chat del sitio lo enseña al momento. El correo lo avisa EmailReplyWorker.
  def accepted?(message) = @kind == 'web' || (@kind != 'email' && message.source_id.present?)

  def failed(message)
    error = message.external_error.to_s
    found = Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(@inbox), error: error) if error.present?
    @test.assign_attributes(send_status: 'failed', send_error: [found&.title, error.presence].compact.uniq.join(' · ').truncate(500))
  end

  def resolved? = @test.receive_status != 'pending' && send_resolved?

  def send_resolved?
    return @test.sent_at < RECEIPT_WAIT.ago if @test.send_status == 'accepted' && RECEIPTS.include?(@kind)

    %w[pending sending].exclude?(@test.send_status)
  end
end
