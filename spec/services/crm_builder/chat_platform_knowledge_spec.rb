# frozen_string_literal: true

require 'rails_helper'

# 2026-12-07 — el Constructor conoce todo lo que ya hay en Kontrolya (las guías de Dali), no solo sus piezas: lo que
# existe va al plano como «features» (no como solicitud) y una solicitud no se anota dos veces.
RSpec.describe CrmBuilder::Chat do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }
  let(:chat) { described_class.new(blueprint) }

  it 'Dali ve en su prompt lo que ya existe en la plataforma (p. ej. el portal del cliente)' do
    prompt = chat.send(:system_prompt)
    expect(prompt).to include('YA EXISTE EN KONTROLYA')
    expect(prompt).to include('tareas_cliente: Tareas con el cliente y su portal')
  end

  it 'el plano guarda solo claves de guías que existen, sin repetir, y se suman' do
    data = CrmBuilder::Plan.merge(blueprint.data, 'features' => %w[tareas_cliente inventada tareas_cliente])
    data = CrmBuilder::Plan.merge(data, 'features' => %w[cotizaciones])
    expect(data['features']).to eq(%w[tareas_cliente cotizaciones])
  end

  it 'la misma solicitud con otras palabras no se anota dos veces' do
    chat.send(:add_request, 'quiero facturar electrónico desde aquí')
    chat.send(:add_request, 'Facturación electrónica desde Kontrolya')
    chat.send(:add_request, 'Nómina')
    expect(blueprint.reload.data['requests']).to eq(['quiero facturar electrónico desde aquí', 'Nómina'])
  end

  it 'lo del día a día se lo pasa a Dali, el asistente: el mensaje lleva la pregunta' do
    allow(chat).to receive(:run) do
      chat.send(:hand_off, '¿cuánto vendí este mes?')
      'Eso te lo contesta Dali, tu asistente: ya te lo abrí a un lado.'
    end
    chat.reply('¿cuánto vendí este mes?')
    expect(blueprint.reload.messages.last).to include('role' => 'assistant', 'ask' => '¿cuánto vendí este mes?')
  end
end
