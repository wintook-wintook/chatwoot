require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K3: avisar que una falla nuestra ya quedó. Una vez a cada quien, por la campanita y su chat.
RSpec.describe Support::FaultNotice do
  include ActiveJob::TestHelper

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }
  let(:pedro) { person(acme, 'Pedro') }
  let(:ana) { person(acme, 'Ana') }
  let(:lu) { person(beta, 'Lu') }
  let!(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { chat: true } })
  end
  let(:text) { 'Ya corregimos la falla. Inténtalo de nuevo.' }

  around { |example| I18n.with_locale(:es) { example.run } }

  before { person(kontrolya, 'Soporte') }

  def person(account, name)
    create(:user, account: account, role: :administrator, name: name, email: "#{name.downcase}#{SecureRandom.hex(3)}@prueba.test")
  end

  def asked(user, problem = 'no contesta mi agente')
    SupportSession.open!(account: user.account_users.first.account, user: user, problem: problem)
  end

  def row(user, **extra) = { account_id: user.account_users.first.account_id, user_id: user.id }.merge(extra)

  def fault(*affected, key: 'code.app/x.rb:1')
    ticket = Support::Escalation.create_case(title: 'Falla nuestra', description: 'x')
    ticket.update!(metadata: ticket.metadata.to_h.merge('support_fault' => { key: key, affected: affected }.deep_stringify_keys))
    ticket
  end

  def send!(ticket, **)
    described_class.new(ticket).send!(text: text, published: true, **).tap { perform_enqueued_jobs(only: Support::FaultNoticeJob) }
  end

  def bells(user) = user.notifications.where(notification_type: 'support_fault_fixed')
  def chats(user) = portal.portal_chats.where(visitor_key: "u#{user.id}")

  it 'tres afectados y dos clics: tres avisos, sin repetir a quien le pasó dos veces' do
    ticket = fault(row(pedro), row(pedro), row(ana), row(lu))
    expect(send!(ticket)).to eq(3)
    expect { send!(ticket.reload) }.to raise_error(described_class::Error, /Ya se le avisó a todos/)

    [pedro, ana, lu].each do |user|
      expect(bells(user).count).to eq(1)
      expect(chats(user).sole.messages.sole).to have_attributes(role: 'assistant', content: text)
    end
    expect(ticket.support_fault_notices.pluck(:via).uniq).to eq([%w[bell chat]])
    expect(ticket.case_events.where(event_type: :internal_note).last.payload['content']).to include('3 personas')
    expect(Support::KnownFault.new(ticket.reload).state).to eq('fixed')
  end

  it 'quien ya no está en esa empresa no recibe, ni si salió después del clic' do
    ticket = fault(row(pedro), row(ana), row(lu))
    pedro.account_users.destroy_all
    described_class.new(ticket).send!(text: text, published: true)
    lu.account_users.destroy_all
    SupportFaultNotice.find_each { |notice| Support::FaultNoticeJob.perform_now(notice) }
    expect([pedro, ana, lu].map { |user| bells(user).count }).to eq([0, 1, 0])
  end

  it 'a quien se sumó después, sí; y entregar dos veces el mismo aviso no lo repite' do
    ticket = fault(row(pedro))
    send!(ticket)
    meta = ticket.reload.metadata
    ticket.update!(metadata: meta.deep_merge('support_fault' => { 'affected' => meta['support_fault']['affected'] + [row(lu).stringify_keys] }))
    expect(send!(ticket)).to eq(1)
    SupportFaultNotice.find_each { |notice| Support::FaultNoticeJob.perform_now(notice) }
    expect([pedro, lu].map { |user| [bells(user).count, chats(user).count] }).to eq([[1, 1], [1, 1]])
  end

  it 'sin publicar, sin texto o en un caso que no es falla nuestra: no avisa' do
    ticket = fault(row(pedro))
    expect { send!(ticket, published: false) }.to raise_error(described_class::Error, /publicada/)
    expect { send!(ticket, published: 'true') }.to raise_error(described_class::Error, /publicada/)
    expect { send!(ticket, text: ' ') }.to raise_error(described_class::Error, /Escribe el aviso/)
    expect { send!(Support::Escalation.create_case(title: 'Otro', description: 'x')) }.to raise_error(described_class::Error, /Falla nuestra/)
    expect(SupportFaultNotice.count).to eq(0)
    expect(ticket.reload.metadata['support_fault']).not_to have_key('fixed_at')
  end

  it 'va en la plática donde preguntó, con lo que contó, y la campanita la abre' do
    session = asked(pedro)
    chat = portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{pedro.id}", user: pedro, support_account_id: acme.id,
                                       support_session: session)
    send!(fault(row(pedro, session_id: session.id)))

    expect(chats(pedro).sole).to eq(chat)
    expect(chat.messages.sole.content).to include('«no contesta mi agente»', text)
    bell = bells(pedro).sole
    expect(bell.meta).to eq('text' => text, 'url' => "/hc/#{portal.slug}/es#preguntale-#{chat.id}")
    expect(chat.messages.sole.choices).to eq(['Ya quedó', 'Sigue igual'])
    expect(bell).to have_attributes(account: acme, push_message_title: 'Ya se corrigió una falla que te pasó', push_message_body: text)
    expect(bell.push_event_data[:primary_actor]).to eq(id: SupportFaultNotice.last.id)
  end

  it 'el que pidió una persona no tiene revisión: se le avisa por su plática' do
    ticket = Support::Escalation.create_case(title: 'De Pedro', description: 'x')
    chat = portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{pedro.id}", user: pedro, support_account_id: acme.id)
    chat.messages.create!(role: 'assistant', content: 'x', case_ticket: ticket)
    expect(send!(fault({ account_id: acme.id, user_id: nil, case_ticket_id: ticket.id }))).to eq(1)
    expect(bells(pedro).count).to eq(1)
  end

  it 'con el chat apagado solo va la campanita' do
    portal.update!(config: portal.config.merge('community' => { 'chat' => false }))
    send!(fault(row(pedro)))
    expect(bells(pedro).sole.meta).to eq('text' => text)
    expect(PortalChat.count).to eq(0)
  end

  it 'propone el texto con el nombre de la pantalla, sin nombrar archivos' do
    allow(Support::ScreenTexts).to receive(:action_label).with('contacts', 'show').and_return('abrir el contacto')
    texts = %w[system.server_error.contacts.show system.queue code.app/x.rb:1].map { |key| described_class.new(fault(key: key)).suggested_text }
    expect(texts[0]).to include('al abrir el contacto')
    expect(texts[1]).to include('atrasaba los mensajes')
    expect(texts[2]).to eq('Ya corregimos la falla que tuviste. Inténtalo de nuevo, por favor.')
  end

  it 'al borrar el caso se van sus avisos y su campanita' do
    ticket = fault(row(pedro))
    send!(ticket)
    ticket.reload.destroy!
    expect([SupportFaultNotice.count, bells(pedro).count]).to eq([0, 0])
  end

  describe 'si preguntó por un canal' do
    let(:inbox) { create(:inbox, account: kontrolya, channel: create(:channel_telegram, account: kontrolya)) }
    let(:contact_inbox) { create(:contact_inbox, contact: create(:contact, account: kontrolya), inbox: inbox, source_id: '111') }
    let(:conversation) { create(:conversation, account: kontrolya, inbox: inbox, contact: contact_inbox.contact, contact_inbox: contact_inbox) }
    let(:ticket) do
      session = asked(pedro)
      portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{pedro.id}", user: pedro, support_account_id: acme.id, support_session: session,
                                  conversation: conversation)
      fault(row(pedro, session_id: session.id))
    end

    before do
      stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot', message_id: 1 } }.to_json,
                                                       headers: { 'Content-Type' => 'application/json' })
      SupportChannelInbox.create!(inbox: inbox, active: true)
    end

    def link! = SupportChannelLink.create!(contact_inbox: contact_inbox, user: pedro, source_id: '111', last_used_at: Time.current)

    it 'también le llega por ahí si sigue siendo suyo y se le puede escribir' do
      link!
      send!(ticket)
      expect(conversation.messages.outgoing.sole.content).to include(text)
      expect(SupportFaultNotice.last.via).to eq(%w[bell chat Telegram])
      expect(chats(pedro).where(conversation_id: nil).count).to eq(1)
    end

    it 'desvinculado, sin ventana o si el canal truena: solo campanita y chat, una vez' do
      link!.revoke!
      send!(ticket)
      expect(conversation.messages.outgoing.count).to eq(0)

      SupportFaultNotice.delete_all
      link!
      allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(false) # rubocop:disable RSpec/AnyInstance
      send!(ticket.reload)
      expect(conversation.messages.outgoing.count).to eq(0)

      SupportFaultNotice.delete_all
      allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(true) # rubocop:disable RSpec/AnyInstance
      allow(DaliChannels::Outbox).to receive(:new).and_raise('sin red')
      send!(ticket.reload)
      expect(SupportFaultNotice.last).to have_attributes(via: %w[bell chat], sent_at: be_present)
    end
  end
end
