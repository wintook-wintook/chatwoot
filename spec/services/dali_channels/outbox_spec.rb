require 'rails_helper'

# docs/dali_soporte_canales_plan.md C3: lo que de verdad sale hacia cada plataforma cuando la respuesta lleva botones.
RSpec.describe DaliChannels::Outbox do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account, config: { community: { chat: true } }) }
  let(:items) { [{ 'title' => 'Ya quedó', 'value' => 'Ya quedó' }, { 'title' => 'Sigue igual', 'value' => 'Sigue igual' }] }

  before { create(:user, account: account) }

  def deliver(inbox, source_id, **conversation)
    contact_inbox = create(:contact_inbox, contact: create(:contact, account: account), inbox: inbox, source_id: source_id)
    talk = create(:conversation, account: account, inbox: inbox, contact: contact_inbox.contact, contact_inbox: contact_inbox, **conversation)
    create(:message, account: account, inbox: inbox, conversation: talk, message_type: :incoming, content: 'hola')
    described_class.new(talk, portal, 1).say('Revisé *tu canal*', items: items)
    message = talk.messages.outgoing.last
    SendReplyJob.perform_now(message.id)
    message.reload
  end

  it 'Telegram: teclado con las opciones' do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { ok: true, result: { username: 'bot', message_id: 5 } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    message = deliver(create(:inbox, account: account, channel: create(:channel_telegram, account: account)), '111',
                      additional_attributes: { chat_id: '111' })
    expect(message.source_id).to eq('5')
    sent = have_requested(:post, /sendMessage/).with { |request| CGI.unescape(request.body).include?('"callback_data":"Ya quedó"') }
    expect(WebMock).to sent
  end

  it 'WhatsApp: botones de respuesta' do
    stub_request(:post, %r{graph.facebook.com/.*/messages}).to_return(status: 200, body: { messages: [{ id: 'wa1' }] }.to_json,
                                                                      headers: { 'Content-Type' => 'application/json' })
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    expect(deliver(channel.inbox, '5215512345678').source_id).to eq('wa1')
    sent = have_requested(:post, %r{graph.facebook.com/.*/messages}).with do |request|
      body = JSON.parse(request.body)
      action = body.dig('interactive', 'action')
      action = JSON.parse(action) if action.is_a?(String)
      body['type'] == 'interactive' && action['buttons'].map { |button| button.dig('reply', 'title') } == ['Ya quedó', 'Sigue igual']
    end
    expect(WebMock).to sent
  end

  it 'sale como Dali Soporte, no como alguien del equipo' do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    talk = create(:conversation, account: account, inbox: create(:inbox, account: account, channel: create(:channel_telegram, account: account)))
    described_class.new(talk, portal, 7).say('Hola')
    expect(talk.messages.outgoing.last).to have_attributes(additional_attributes: { 'dali_until' => 7 }, content_type: 'text')
    expect(talk.messages.outgoing.last.content_attributes).to include('ai_agent' => true, 'ai_agent_name' => 'Dali Soporte')
    expect(Motor2::InboxRouter.person_wrote?(talk)).to be(false)
  end
end
