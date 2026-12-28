require 'rails_helper'

# docs/dali_soporte_canales_plan.md C2: por aquí pasan todos los mensajes que entran al sistema. Nunca contestan dos.
RSpec.describe DaliChannels do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let!(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account, config: { community: { chat: true } }) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_telegram, account: account)) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
  end

  def activate = SupportChannelInbox.create!(inbox: inbox, active: true)
  def message(type = :incoming) = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: 'hola')

  it 'activa: el mensaje va a Dali y a nadie más; sin activar, todo sigue igual' do
    expect { message }.to have_enqueued_job(ContactTrackingResponseAnalyzerJob)
    activate
    clear_enqueued_jobs
    message
    expect(DaliChannels::ReplyJob).to have_been_enqueued.once
    expect(ContactTrackingResponseAnalyzerJob).not_to have_been_enqueued
    expect { message(:outgoing) }.not_to have_enqueued_job(DaliChannels::ReplyJob)
  end

  it 'si después le ponen otro agente, contesta ese' do
    activate
    allow(Motor2::InboxRouter).to receive(:principal).and_return(instance_double(TrackingTemplate, name: 'Vendedor', motor2: {}))
    expect(described_class.blocker(inbox)).to eq({ kind: 'agent', name: 'Vendedor' })
    expect(described_class.takes?(message)).to be(false)
  end

  it 'con un bot externo no se puede activar' do
    create(:agent_bot_inbox, inbox: inbox, agent_bot: create(:agent_bot, account: account))
    expect { activate }.to raise_error(ActiveRecord::RecordInvalid, /otro agente/)
  end

  it 'solo bandejas de la cuenta del portal y de canales que confirman quién escribe' do
    mail = create(:inbox, account: account, channel: create(:channel_email, account: account))
    foreign = create(:inbox, channel: create(:channel_line))
    [mail, foreign].each { |box| expect(SupportChannelInbox.new(inbox: box, active: true)).not_to be_valid }
  end

  it 'con el chat del portal apagado no contesta' do
    activate
    portal.update!(config: { community: { chat: false } })
    expect(described_class.takes?(message)).to be(false)
  end

  it 'si algo truena, el mensaje sigue su camino de siempre' do
    allow(SupportChannelInbox).to receive(:on?).and_raise(ActiveRecord::StatementInvalid, 'x')
    expect { message }.to have_enqueued_job(ContactTrackingResponseAnalyzerJob)
  end

  it 'un turno a la vez por conversación: si Dali sigue pensando, el otro espera' do
    activate
    waiting = message
    Redis::Alfred.set("dali_channels:turn:#{conversation.id}", 1, ex: 60)
    allow(DaliChannels::Turn).to receive(:new)
    expect { DaliChannels::ReplyJob.perform_now(waiting.id) }.to have_enqueued_job(DaliChannels::ReplyJob).with(waiting.id)
    expect(DaliChannels::Turn).not_to have_received(:new)
  end
end
