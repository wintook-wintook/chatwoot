# frozen_string_literal: true

require 'rails_helper'

# Informes › Análisis de conversaciones: una persona, comparar al equipo, la muestra sin chat interno y los números.
RSpec.describe Cases::Ai::SellerReview do
  let(:account) { create(:account) }
  let(:juan) { create(:user, account: account, role: :agent, name: 'Juan') }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:inbox) { create(:inbox, account: account) }
  let!(:mine) { create(:conversation, account: account, inbox: inbox, assignee: juan, first_reply_created_at: 10.minutes.from_now) }
  let!(:other) { create(:conversation, account: account, inbox: inbox, assignee: ana) }

  before do
    create(:message, conversation: mine, account: account, inbox: inbox, message_type: :incoming, content: '¿Cuánto cuesta?')
    create(:message, conversation: other, account: account, inbox: inbox, message_type: :incoming, content: 'Hola')
    # Sus números salen de los tiempos medidos (Reports::AttentionByUser): 10 minutos a la primera respuesta.
    ReportingEvent.create!(account: account, name: 'first_response', value: 600, user_id: juan.id, conversation: mine)
  end

  it 'evalúa solo las de la persona, limpia lo que contesta y trae sus números', :aggregate_failures do
    red = { 'key' => 'next_step', 'level' => 'red', 'why' => 'No pide cita', 'example' => mine.display_id }
    raw = { 'summary' => 'Contesta, pero no cierra', 'scores' => [red, { 'key' => 'inventado', 'level' => 'green' }],
            'strengths' => [{ 'text' => 'Rápido', 'example' => 999_999 }],
            'improve' => [{ 'text' => 'Pedir la cita', 'example' => mine.display_id, 'better' => '¿Te aparto el jueves?' }],
            'lost_sales' => [{ 'conversation' => other.display_id, 'why' => 'ajena' }] }
    service = described_class.new(account: account)
    allow(service).to receive(:chat) do |system:, user:, **|
      expect(user).to include("##{mine.display_id} ")
      expect(user).not_to include("##{other.display_id} ")
      expect(system).to include('next_step')
      raw
    end

    result = service.review(user: juan, range: nil, limit: 50, focus: 'sales')
    expect(result['scores'].pluck('key')).to eq(Cases::Ai::ReviewFocus::CRITERIA['sales'].keys)
    expect(result['scores'].find { |s| s['key'] == 'next_step' }).to include('level' => 'red', 'why' => 'No pide cita', 'example' => mine.display_id)
    expect(result['scores'].find { |s| s['key'] == 'speed' }).to include('level' => 'none')
    expect(result['strengths'].first['example']).to be_nil
    expect(result['improve'].first['better']).to eq('¿Te aparto el jueves?')
    expect(result['lost_sales']).to be_empty
    expect(result['stats']).to include('handled' => 1, 'first_reply_minutes' => 10)
  end

  it 'deja fuera el chat interno del equipo' do
    internal = InternalChannel::Setup.new(account).call
    create(:conversation, account: account, inbox: internal, assignee: juan)
    expect(Cases::Ai::ConversationSample.take(account, limit: 50, user_id: juan.id)).to eq([mine])
  end

  it 'compara al equipo en una sola lectura, una fila por persona' do
    team = Cases::Ai::TeamReview.new(account: account)
    allow(team).to receive(:chat).and_return(
      'team' => 'Nadie pide el siguiente paso',
      'people' => [{ 'ref' => 'P1', 'scores' => [{ 'key' => 'speed', 'level' => 'green', 'why' => 'rápido' }], 'strength' => 'Rápido',
                     'improve' => 'Cerrar' }]
    )
    result = team.review(range: nil, limit: 40, focus: 'sales')
    expect(result['people'].map { |row| row.dig('user', 'id') }).to contain_exactly(juan.id, ana.id)
    expect(result['team']).to eq('Nadie pide el siguiente paso')
    expect(result['people'].first['stats']).to include('handled' => 1)
    expect(team).to have_received(:chat).once
  end
end
