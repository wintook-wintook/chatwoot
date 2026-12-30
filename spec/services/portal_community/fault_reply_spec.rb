require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K4: «Ya quedó» / «Sigue igual» al aviso, y la falla que vuelve.
RSpec.describe PortalCommunity::FaultReply do
  include ActiveJob::TestHelper

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:owner) { person(kontrolya, 'Soporte') }
  let(:acme) { create(:account, name: 'Acme') }
  let(:pedro) { person(acme, 'Pedro') }
  let(:ana) { person(acme, 'Ana') }
  let!(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { chat: true } })
  end
  let(:ticket) do
    Support::Escalation.create_case(title: 'Falla nuestra', description: 'x').tap do |fault|
      affected = [pedro, ana].map { |user| { account_id: acme.id, user_id: user.id, session_id: session_of(user).id } }
      fault.update!(assignee: owner, metadata: { support_fault: { key: 'code.app/x.rb:1', affected: affected } })
      SupportSession.where(user: [pedro, ana]).find_each { |session| session.escalate!(fault) }
    end
  end

  around { |example| I18n.with_locale(:es) { example.run } }

  before { owner }

  def person(account, name)
    create(:user, account: account, role: :administrator, name: name, email: "#{name.downcase}#{SecureRandom.hex(3)}@prueba.test")
  end

  def session_of(user) = SupportSession.open!(account: acme, user: user, problem: 'no contesta mi agente')

  def notify!
    Support::FaultNotice.new(ticket.reload).send!(text: 'Ya corregimos la falla.', published: true)
    perform_enqueued_jobs(only: Support::FaultNoticeJob)
  end

  def close! = ticket.reload.update!(status: :closed, closed_at: Time.current)
  def chat_of(user) = portal.portal_chats.find_by!(visitor_key: "u#{user.id}")

  # Como el navegador. Si el código no lo decide, contestaría el modelo.
  def say(user, text)
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:respond) # rubocop:disable RSpec/AnyInstance
      .and_return(PortalCommunity::DaliAnswer::Result.new(content: 'MODELO', choices: [], article_ids: [], answered: true, support: true))
    PortalCommunity::ChatReply.new(portal: portal, chat: chat_of(user), user: user, author_name: user.name).answer(text)
  end

  def notes = ticket.reload.case_events.where(event_type: :internal_note).map { |event| event.payload['content'] }
  def owner_bells = owner.notifications.where(notification_type: 'support_fault_returned')

  it '«Ya quedó»: su revisión queda resuelta y el caso sigue cerrado' do
    notify!
    close!
    expect(say(pedro, 'ya quedó, gracias').content).to include('Qué bueno')
    expect(SupportFaultNotice.find_by(user: pedro)).to have_attributes(answer: 'worked', answered_at: be_present)
    expect(SupportSession.where(user: [pedro, ana]).order(:id).pluck(:status)).to eq(%w[resolved escalated])
    expect(ticket.reload.status).to eq('closed')
    expect(owner_bells.count).to eq(0)
  end

  it '«Sigue igual»: reabre el caso con nota y avisa a su responsable, una vez aunque lo digan dos' do
    notify!
    close!
    expect(say(pedro, 'Sigue igual').content).to include('Volvimos a abrir el caso')
    expect(ticket.reload).to have_attributes(status: 'in_progress', reopen_count: 1)
    expect(notes).to include('Pedro (Acme) contestó que sigue igual.')
    expect(owner_bells.sole).to have_attributes(primary_actor: ticket, push_message_title: include(ticket.folio.to_s),
                                                push_message_body: 'Pedro (Acme) contestó que sigue igual.')

    say(ana, 'Sigue igual')
    expect(notes).to include('Ana (Acme) contestó que sigue igual.')
    expect(ticket.reload.reopen_count).to eq(1)
    expect(owner_bells.count).to eq(1)
  end

  it 'corregida otra vez: se avisa otra vez a todos' do
    notify!
    say(pedro, 'Sigue igual')
    expect(Support::KnownFault.new(ticket.reload).state).to eq('returned')
    travel_to(1.day.from_now) { notify! }
    expect(SupportFaultNotice.group(:user_id).count.values).to eq([2, 2])
    expect(Support::KnownFault.new(ticket.reload).state).to eq('fixed')
  end

  it 'otra cosa, o ya contestado: sigue la plática normal' do
    notify!
    expect(say(pedro, '¿y mis campañas?').content).to eq('MODELO')
    expect(say(pedro, 'Sigue igual').content).to eq('MODELO')
    expect(SupportFaultNotice.find_by(user: pedro).answer).to be_nil
    say(ana, 'Ya quedó')
    expect(say(ana, 'Sigue igual').content).to eq('MODELO')
  end

  it 'por un canal: van los botones con número y se anota aunque la plática la lleve el equipo' do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot', message_id: 1 } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    inbox = create(:inbox, account: kontrolya, channel: create(:channel_telegram, account: kontrolya))
    from = create(:contact_inbox, contact: create(:contact, account: kontrolya), inbox: inbox, source_id: '111')
    conversation = create(:conversation, account: kontrolya, inbox: inbox, contact: from.contact, contact_inbox: from)
    SupportChannelInbox.create!(inbox: inbox, active: true)
    SupportChannelLink.create!(contact_inbox: from, user: pedro, source_id: '111', last_used_at: Time.current)
    ticket
    portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{pedro.id}", user: pedro, support_account_id: acme.id,
                                conversation: conversation, support_session: SupportSession.find_by(user: pedro))
    create(:message, account: kontrolya, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: owner, content: 'Lo veo yo')
    notify!
    sent = conversation.messages.outgoing.reorder(:id).last
    expect([sent.content, sent.content_attributes.to_json].join).to include('Ya corregimos la falla.', 'Sigue igual')

    message = create(:message, account: kontrolya, inbox: inbox, conversation: conversation, message_type: :incoming, content: '2',
                               sender: from.contact)
    DaliChannels::Turn.new(message).call
    expect(SupportFaultNotice.find_by(user: pedro).answer).to eq('still')
    expect(conversation.messages.outgoing.reorder(:id).last.content).to include('Volvimos a abrir el caso')

    other = create(:message, account: kontrolya, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'hola',
                             sender: from.contact)
    expect { DaliChannels::Turn.new(other).call }.not_to(change { conversation.messages.outgoing.count })
  end
end
