# frozen_string_literal: true

require 'rails_helper'

# Escalamiento por bandeja: nivel 1 avisa al responsable, nivel 2 escala (y reasigna); una vez por ciclo.
RSpec.describe Conversations::Escalation::Runner do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana', display_name: 'Ana') }
  let(:luis) { create(:user, account: account, role: :agent, name: 'Luis', display_name: 'Luis') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: ana) }

  before do
    [ana, luis].each { |user| create(:inbox_member, inbox: inbox, user: user) }
    Conversations::Escalation::Settings.save(inbox, enabled: true, level1_minutes: 15, level2_minutes: 45,
                                                    target_type: 'user', target_id: luis.id, reassign: true)
    # Prendido desde ayer: lo de estas pruebas empezó a esperar después.
    config = inbox.auto_assignment_config
    inbox.update!(auto_assignment_config: config.merge('escalation' => config['escalation'].merge('enabled_at' => 1.day.ago.utc.iso8601)))
  end

  def customer_wrote(ago)
    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :incoming,
                     sender: conversation.contact, created_at: ago.ago)
  end

  def escalations(user) = Notification.where(user: user, notification_type: :conversation_escalation)

  it 'antes del nivel 1 no hace nada' do
    customer_wrote(10.minutes)
    described_class.new.call
    expect(escalations(ana)).to be_empty
  end

  it 'nivel 1: avisa al responsable una sola vez, con su línea en la conversación' do
    customer_wrote(20.minutes)
    2.times { described_class.new.call }

    expect(escalations(ana).count).to eq(1)
    expect(escalations(ana).first.push_message_title).to include('lleva 20 min esperando respuesta')
    expect(conversation.messages.activity.last.content).to eq('Lleva 20 min esperando respuesta: se avisó a Ana.')
    expect(conversation.reload.assignee).to eq(ana)
  end

  it 'nivel 2: escala a quien atiende lo escalado, se la asigna y pone la etiqueta' do
    customer_wrote(50.minutes)
    described_class.new.call

    expect(conversation.reload.assignee).to eq(luis)
    expect(conversation.label_list).to include('escalada')
    note = escalations(luis).first
    expect(note.push_message_body).to include('Le tocaba a Ana. Ahora es tuya.')
    expect(ReportingEvent.where(name: 'conversation_escalated', conversation_id: conversation.id).pick(:value, :user_id))
      .to eq([2.0, ana.id])
  end

  it 'con responsable fijo solo avisa, no reasigna' do
    conversation.contact.update!(owner_id: ana.id)
    customer_wrote(50.minutes)
    described_class.new.call

    expect(conversation.reload.assignee).to eq(ana)
    expect(escalations(luis).first.push_message_body).to include('responsable fijo')
  end

  it 'si le contestan y vuelve a escribir, empieza otro ciclo' do
    customer_wrote(20.minutes)
    described_class.new.call
    create(:message, account: account, conversation: conversation, inbox: inbox, message_type: :outgoing, sender: ana,
                     created_at: 18.minutes.ago)
    customer_wrote(16.minutes)
    described_class.new.call

    expect(escalations(ana).count).to eq(2)
  end

  it 'apagado no hace nada' do
    Conversations::Escalation::Settings.save(inbox, enabled: false)
    customer_wrote(50.minutes)
    described_class.new.call
    expect(Notification.where(notification_type: :conversation_escalation)).to be_empty
  end

  it 'guardar el tope desde «Agentes» no borra el escalamiento' do
    inbox.update!(auto_assignment_config: { max_assignment_limit: 3 })
    expect(Conversations::Escalation::Settings.for(inbox.reload)).to include('enabled' => true, 'target_id' => luis.id)
  end

  it 'si ya era de quien atiende lo escalado, no dice «ahora es tuya»' do
    conversation.update!(assignee: luis)
    customer_wrote(50.minutes)
    described_class.new.call

    expect(escalations(luis).first.push_message_body).to end_with('Te toca darle seguimiento.')
    expect(conversation.messages.activity.last.content).to eq('Lleva 50 min esperando respuesta: se escaló a Luis.')
  end

  it 'no escala lo que ya esperaba antes de prenderlo' do
    customer_wrote(50.minutes)
    Conversations::Escalation::Settings.save(inbox, enabled: false)
    Conversations::Escalation::Settings.save(inbox, enabled: true)
    described_class.new.call

    expect(Notification.where(notification_type: :conversation_escalation)).to be_empty
  end
end
