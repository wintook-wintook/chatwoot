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

  # Dali dijo «33 en ejecución» y eran todos los que existen (plática real, 30/12/2026).
  describe 'qué agentes IA trabajan' do
    let(:hidden) { create(:inbox, account: account, name: 'Dirección') }

    def agent_named(name, **) = create(:tracking_template, account: account, name: name, **)

    def follow(template, conversation, status: 'active')
      create(:contact_tracking, account: account, inbox: conversation.inbox, contact: conversation.contact, conversation_id: conversation.id,
                                status: status, tracking_template: template)
    end

    def by(name, user = admin) = facts(user, 'agente_ia')[:lista].find { |item| item[:nombre] == name }

    before do
      agent_named('Apagado')
      agent_named('Zoe', engine: '2', attending: true, attend_inbox_ids: [inbox.id, hidden.id])
    end

    it 'separa los que existen de los que trabajan, y estos van primero' do
      found = facts(admin, 'agente_ia')
      expect(found).to include(total: 2, trabajando: 1, nota: include('los que existen'))
      expect(found[:lista].pluck(:nombre, :trabaja)).to eq([%w[Zoe sí], %w[Apagado no]])
      expect(by('Zoe')[:atiende]).to eq(['«Dirección» (la atiende)', '«Ventas» (la atiende)'])
      expect(facts(admin, 'agente_ia', 'apagado')).to include(trabaja: 'no')
    end

    it 'cuenta las conversaciones en curso; no las que terminaron ni las del Probador' do
      seller = agent_named('Vendedor')
      follow(seller, create(:conversation, account: account, inbox: inbox))
      follow(seller, create(:conversation, account: account, inbox: inbox), status: 'completed')
      tested = create(:conversation, account: account, inbox: inbox, additional_attributes: { AgentTester::Sandbox::MARK => true })
      follow(agent_named('Probado'), tested)
      expect(by('Vendedor')).to include(trabaja: 'sí', conversaciones_en_curso: 1)
      expect(by('Probado')).to include(trabaja: 'no')
    end

    it 'la campaña en curso cuenta; la pausada, no' do
      { 'Una' => 'running', 'Dos' => 'paused' }.each do |name, status|
        TrackingCampaign.create!(account: account, name: name, status: status, inbox: inbox, tracking_template: agent_named(name))
      end
      expect(by('Una')).to include(trabaja: 'sí', campanas_en_curso: 1)
      expect(by('Dos')).to include(trabaja: 'no')
    end

    it 'una automatización que vale para todas no cuenta la bandeja del Probador' do
      AgentTester::Sandbox.new(account).inbox
      seller = agent_named('Vendedor')
      create(:automation_rule, account: account, actions: [{ action_name: 'assign_tracking_template', action_params: [seller.id] }], conditions: [])
      attended = by('Vendedor')[:atiende].join
      expect(attended).to include('Ventas')
      expect(attended).not_to include('Probador')
    end

    it 'a quien no ve una bandeja se le cuenta, sin su nombre' do
      create(:inbox_member, inbox: inbox, user: agent)
      agents = TrackingTemplate.where(account_id: account.id)
      zoe = agents.find_by(name: 'Zoe')
      work = Support::AgentsAtWork.new(account, agents, inboxes: account.inboxes.where(id: inbox.id))
      expect(work.of(zoe)[:atiende]).to eq(['«Ventas» (la atiende)', '1 que esta persona no ve'])
    end
  end

  it 'equipos y etiquetas' do
    create(:label, account: account, title: 'vip')
    create(:team, account: account, name: 'soporte')
    expect(facts(agent, 'etiquetas')).to eq(total: 1, lista: ['vip'])
    expect(facts(agent, 'equipos')[:lista]).to eq([{ nombre: 'soporte', integrantes: 0 }])
  end
end
