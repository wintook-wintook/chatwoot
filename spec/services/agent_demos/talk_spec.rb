# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AgentDemos::Talk do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', display_name: 'Sofi', enabled: true,
                                           inbox_ids: [inbox.id], settings: {} }, user: admin).save
  end
  let(:link) { AgentDemos::Links.create!(agent, user: admin, days: 3, name: 'Demo Pérez', max_messages: 5) }
  let(:chat) { link.chats.create!(account: account) }
  let(:talk) { described_class.new(chat) }

  before do
    allow_any_instance_of(Motor2::Probe).to receive(:call).and_return( # rubocop:disable RSpec/AnyInstance
      { reply: 'Hola, soy Sofi. ¿En qué te ayudo?', state: { 'step' => 1 }, previews: [{ name: 'foto.jpg', url: '/x.jpg', image: true }] }
    )
  end

  it 'guarda la plática en la bandeja «Pruebas de agentes» y el agente contesta' do
    talk.say!('Hola, ¿qué venden?')

    conversation = chat.reload.conversation
    expect(conversation.inbox).to eq(AgentDemos::Inbox.find(account))
    expect(conversation.inbox.channel).to be_a(Channel::Api)
    expect(conversation.label_list).to include('prueba-de-agente')
    expect(conversation.assignee).to eq(admin)
  end

  it 'guarda la memoria del agente y le enseña al prospecto la respuesta con sus archivos' do
    result = talk.say!('Hola, ¿qué venden?')

    expect(chat.reload.state).to eq('step' => 1)
    expect(result[:messages].pluck(:role)).to eq(%w[user agent])
    expect(result[:messages].last[:files].first['name']).to eq('foto.jpg')
    expect(result[:ended]).to be_nil
  end

  it 'si una persona del equipo contesta, el agente se calla y su mensaje le sale al prospecto' do
    talk.say!('Hola')
    Messages::MessageBuilder.new(admin, chat.conversation, { content: 'Soy Ana, ¿te explico?', private: false }).perform

    expect(talk).to be_human_took_over
    expect { talk.say!('Sí, por favor') }.not_to(change { chat.conversation.messages.where(message_type: :outgoing).count })
    expect(talk.messages.last(2).pluck(:role)).to eq(%w[person user])
    expect(talk.messages.find { |m| m[:role] == 'person' }[:sender]).to eq(admin.available_name)
  end

  it 'se acaba al llegar al tope de mensajes o al vencer la liga' do
    5.times { |i| talk.say!("Pregunta #{i}") }

    expect(talk.say!('Otra')[:ended]).to eq('limit')
    link.update!(expires_at: 1.minute.ago)
    expect(described_class.new(chat.reload).ended_reason).to eq('closed')
  end

  it 'guarda los datos que deja el prospecto' do
    talk.say!('Hola')
    talk.visitor!(name: 'Luis Pérez', phone: '55 1234 5678')

    expect(chat.contact.reload.name).to eq('Luis Pérez')
    expect(chat.contact.phone_number).to eq('+525512345678')
    expect(chat.conversation.messages.where(private: true).last.content).to include('Luis Pérez')
  end

  it 'el agente sin IA no rompe la plática' do
    allow_any_instance_of(Motor2::Probe).to receive(:call).and_return({ error: 'sin llave' }) # rubocop:disable RSpec/AnyInstance

    expect(talk.say!('Hola')[:ended]).to eq('error')
  end
end
