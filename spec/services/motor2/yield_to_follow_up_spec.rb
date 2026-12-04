# frozen_string_literal: true

require 'rails_helper'

# Un solo dueño del seguimiento: el agente listo se hace a un lado mientras corre un Seguimiento en la conversación
# y la retoma al terminar; con un agente a medida (motor 1.0) el Seguimiento no arranca.
RSpec.describe Motor2::YieldToFollowUp do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:ready) { create(:tracking_template, account: account, inbox_id: inbox.id, engine: '2', customer_display_name: 'Sofi') }
  let!(:tracking) do
    create(:contact_tracking, account: account, contact: contact, inbox: inbox, conversation: conversation,
                              tracking_template: ready, status: 'active')
  end

  before { allow(AiFollowUps::RunJob).to receive(:perform_later) }

  def delegate
    AiFollowUps::Creator.new(account: account, user: user, conversation: conversation,
                             params: { objective: 'Que confirme la cotización 1520' }).call
  end

  it 'al delegar, el agente listo se hace a un lado y no contesta; al terminar vuelve a atender' do
    follow_up = delegate
    expect(tracking.reload.status).to eq('paused')
    expect(tracking.motor2_state[described_class::KEY]).to eq(follow_up.id)

    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'hola')
    expect(Motor2::Reply).not_to receive(:new)
    Motor2::ReplyJob.perform_now(message.id)

    follow_up.cancel!(by: user)
    expect(tracking.reload.status).to eq('active')
    expect(tracking.motor2_state).not_to have_key(described_class::KEY)
  end

  it 'con un agente a medida vivo el Seguimiento no arranca' do
    tracking.update!(tracking_template: create(:tracking_template, account: account, inbox_id: inbox.id, engine: '1'))
    expect { delegate }.to raise_error(ArgumentError, /seguimiento activo/)
  end

  it '«quién sigue» solo avisa del agente listo de ESTA conversación y si sigue prendido' do
    ready.update!(attending: true)
    other = create(:conversation, account: account, inbox: inbox, contact: contact)
    found = AiFollowUps::WhoFollows.new(account, conversations: Conversation.where(id: other.id), contact_ids: [contact.id]).call
    expect(found[:ready]).to be_nil

    ready.update!(attending: false)
    found = AiFollowUps::WhoFollows.new(account, conversations: Conversation.where(id: conversation.id), contact_ids: [contact.id]).call
    expect(found[:ready]).to be_nil
  end

  it '«quién sigue» separa al agente listo del agente a medida' do
    ready.update!(attending: true)
    found = AiFollowUps::WhoFollows.new(account, conversations: Conversation.where(id: conversation.id), contact_ids: [contact.id]).call
    expect(found[:ready]).to eq(tracking)
    expect(found[:custom]).to be_nil
  end
end
