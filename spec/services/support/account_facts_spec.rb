require 'rails_helper'

# docs/mejoras_agente_soporte_plan.md F3: cómo está configurado algo de la cuenta, con los permisos de quien pregunta.
RSpec.describe Support::AccountFacts do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Admin') }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Beto Agente') }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }

  def facts(user, topic, name = nil)
    member = account.account_users.find_by(user: user)
    described_class.new(account: account, user: user, grant: Access::Grant.for(member)).call(topic, name: name)
  end

  before { [admin, agent, inbox] }

  it 'usuarios: el Administrador ve la lista con su rol; los demás, solo quiénes son sus administradores (D2)' do
    expect(facts(admin, 'usuarios')).to include(total: 2)
    expect(facts(admin, 'usuarios')[:lista].pluck(:nombre)).to eq(['Ana Admin', 'Beto Agente'])
    limited = facts(agent, 'usuarios')
    expect(limited).to include(administradores: ['Ana Admin'])
    expect(limited).not_to have_key(:lista)
  end

  it 'bandeja: sus ajustes sin llaves; la que no es suya no existe para él' do
    create(:inbox_member, inbox: inbox, user: admin)
    inbox.update!(working_hours_enabled: true, greeting_enabled: true, greeting_message: 'Hola')
    found = facts(admin, 'bandeja', 'ventas')
    expect(found).to include(nombre: 'Ventas', saludo: 'Hola', colaboradores: { total: 1, nombres: ['Ana Admin'] }, agentes_ia: 'ninguno')
    expect(found[:horario]).to include('lunes: 09:00 a 17:00', 'domingo: cerrado')
    expect { facts(agent, 'bandeja', 'ventas') }.to raise_error(ArgumentError, /No encontré/)
  end

  it 'con varias parecidas no adivina' do
    create(:inbox, account: account, name: 'Ventas Norte')
    create(:inbox, account: account, name: 'Ventas Sur')
    expect(facts(admin, 'bandeja', 'Ventas')[:nombre]).to eq('Ventas')
    expect { facts(admin, 'bandeja', 'venta') }.to raise_error(ArgumentError, /Hay varias parecidas/)
  end

  it 'conversación: estado y asignado, sin nombrar al cliente' do
    conversation = create(:conversation, account: account, inbox: inbox, assignee: admin)
    found = facts(admin, 'conversacion', "##{conversation.display_id}")
    expect(found).to include(estado: 'abierta', asignada_a: 'Ana Admin', bandeja: 'Ventas')
    expect(found.to_json).not_to include(conversation.contact.name)
    expect { facts(agent, 'conversacion', conversation.display_id.to_s) }.to raise_error(ArgumentError, /no la tiene a la vista/)
  end

  it 'campaña y agente IA: sus ajustes, y nunca las instrucciones del agente' do
    template = create(:tracking_template, account: account, name: 'Vendedor', complementary_prompt: 'SECRETO', ai_context: 'SECRETO')
    campaign = TrackingCampaign.create!(account: account, name: 'Buen Fin', status: 'paused', inbox: inbox, tracking_template: template)
    expect(facts(admin, 'campana', campaign.id.to_s)).to include(nombre: 'Buen Fin', estado: 'en pausa', bandeja: 'Ventas')
    found = facts(admin, 'agente_ia', 'vendedor')
    expect(found).to include(nombre: 'Vendedor')
    expect(found.to_json).not_to include('SECRETO')
  end

  it 'equipos y etiquetas' do
    create(:label, account: account, title: 'vip')
    create(:team, account: account, name: 'soporte')
    expect(facts(agent, 'etiquetas')).to eq(total: 1, lista: ['vip'])
    expect(facts(agent, 'equipos')[:lista]).to eq([{ nombre: 'soporte', integrantes: 0 }])
  end
end
