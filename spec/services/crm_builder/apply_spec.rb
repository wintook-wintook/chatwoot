# frozen_string_literal: true

require 'rails_helper'

# Plan-Constructor-CRM — el plano, el antes y el después, «Construir» y «Deshacer».
RSpec.describe CrmBuilder::Apply do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }
  let(:plan) do
    { 'business' => { 'what' => 'Seminuevos' }, 'modules' => { 'unit_sales' => true },
      'case_types' => [{ 'name' => 'Venta de autos', 'case_class' => 'commercial', 'stages' => ['Nuevo', 'Prueba de manejo', 'Apartado'] }],
      'reasons' => { 'won' => ['Buen precio'], 'lost' => ['Sin crédito'] }, 'task_outcomes' => ['Contestó'],
      'unit_types' => ['car'], 'agents' => [{ 'kind' => 'prospects', 'name' => 'Vendedor IA', 'objective' => 'appointment' }],
      'working_hours' => { 'days' => [1, 2, 3, 4, 5, 6], 'open' => '09:00', 'close' => '19:00' }, 'requests' => ['facturas'] }
  end

  def changes = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account.reload).call, blueprint.reload.data).changes

  before do
    create(:inbox, account: account)
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, plan))
  end

  it 'el plano se limpia: llaves conocidas, plantillas que existen y horario válido' do
    clean = CrmBuilder::Plan.normalize('unit_types' => %w[car nave],
                                       'case_types' => [{ 'name' => 'X', 'case_class' => 'otra', 'stages' => %w[Nuevo Cierre Resuelto] }],
                                       'working_hours' => { 'days' => [1], 'open' => '9am', 'close' => '18:00' }, 'hack' => 1)
    expect(clean['unit_types']).to eq(['car'])
    expect(clean['case_types'].first).to include('case_class' => 'commercial', 'stages' => ['Nuevo'])
    expect(clean['working_hours']).to be_nil
    expect(clean).not_to have_key('hack')
  end

  it 'al calificar (2026-12-10): el plano lleva lo que hace y si lo pasa, y el agente nace así con sus mensajes finales' do
    clean = CrmBuilder::Plan.normalize('agents' => [{ 'kind' => 'prospects', 'name' => 'Vendedor',
                                                      'qualify_actions' => %w[opportunity otra], 'qualify_handoff' => true }])
    expect(clean['agents'].first).to include('qualify_actions' => ['opportunity'], 'qualify_handoff' => true)

    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'agents' => clean['agents']))
    described_class.new(blueprint.reload, admin).call
    agent = account.tracking_templates.find_by(name: 'Vendedor')
    function = Motor2::Config.new(agent).function
    expect(function).to have_attributes(qualify_actions: ['opportunity'], qualify_handoff?: true)
    expect(agent.motor2['answers']['closing_message']).to eq(Motor2::Welcome.default_closing(account, 'qualified'))
  end

  it 'el antes y el después: lo que creará, y nada de lo que ya tiene' do
    expect(changes.pluck('area')).to include('case_types', 'reasons', 'task_outcomes', 'unit_types', 'agents', 'working_hours')
    expect(changes.find { |c| c['area'] == 'agents' }['label']).to include('apagado')
  end

  it 'construye con las piezas de siempre, el agente apagado, y después ya no hay cambios' do
    draft = described_class.new(blueprint, admin).call
    expect(blueprint.reload).to have_attributes(status: 'built', result: include('skipped' => []))
    expect(account.case_types.find_by(name: 'Venta de autos').case_type_columns.pluck(:label)).to include('Prueba de manejo')
    expect(account.case_outcome_reasons.pluck(:label)).to include('Buen precio', 'Sin crédito')
    expect(UnitType.where(account_id: account.id).pluck(:preset)).to eq(['car'])
    expect(TrackingTemplate.find_by(account_id: account.id, name: 'Vendedor IA').attending).to be(false)
    expect(account.inboxes.first.reload.working_hours_enabled).to be(true)
    expect(CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account.reload).call, draft.data).changes).to be_empty
  end

  it 'deshacer regresa todo lo que no se usó; lo usado se retira o se desactiva' do
    described_class.new(blueprint, admin).call
    type = account.case_types.find_by(name: 'Venta de autos')
    CaseTicket.create!(account: account, title: 'Usado', case_type: type, contact: create(:contact, account: account))
    report = CrmBuilder::Undo.new(blueprint.reload).call
    expect(type.reload.retired_at).to be_present
    expect(report['kept'].join).to include('Venta de autos')
    expect(UnitType.where(account_id: account.id)).to be_empty
    expect(TrackingTemplate.find_by(name: 'Vendedor IA').archived_at).to be_present
    expect(account.inboxes.first.reload.working_hours_enabled).to be(false)
    expect(blueprint.reload.status).to eq('undone')
  end

  it 'escalamiento: lo pone en las bandejas que no lo tienen, lo escalado va a quien construye, y se deshace' do
    inbox = account.inboxes.first
    create(:inbox_member, inbox: inbox, user: admin)
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'escalation' => { 'level1_minutes' => 10, 'level2_minutes' => 30 }))
    expect(changes.find { |c| c['area'] == 'escalation' }['label']).to include('1 bandeja(s)', '10 min', '30 min')

    described_class.new(blueprint, admin).call
    expect(Conversations::Escalation::Settings.for(inbox.reload))
      .to include('enabled' => true, 'level1_minutes' => 10, 'level2_minutes' => 30, 'target_id' => admin.id)
    expect(changes.pluck('area')).not_to include('escalation')

    CrmBuilder::Undo.new(blueprint.reload).call
    expect(Conversations::Escalation::Settings.for(inbox.reload)['enabled']).to be(false)
  end

  it 'formato de los mensajes: deja las indicaciones (los combos se quedan) y se deshace' do
    AgentBase::MessageFormat.update!(account, { 'emojis' => 'none' })
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'format_notes' => 'Separado y claro'))
    expect(changes.find { |c| c['area'] == 'format_notes' }['label']).to include('Separado y claro')

    described_class.new(blueprint, admin).call
    expect(AgentBase::MessageFormat.get(account.reload)).to include('notes' => 'Separado y claro', 'emojis' => 'none')

    CrmBuilder::Undo.new(blueprint.reload).call
    expect(AgentBase::MessageFormat.get(account.reload)).to include('notes' => '', 'emojis' => 'none')
  end

  it 'tono de la empresa: lo pone en «Cómo habla tu empresa», el agente que crea lo toma, y se deshace' do
    AgentBase::CompanyVoice.update!(account, { 'signature' => '— Equipo' })
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'company_tone' => 'formal'))
    expect(changes.find { |c| c['area'] == 'company_tone' }['label']).to include('formal y respetuoso (de usted)')

    described_class.new(blueprint, admin).call
    expect(AgentBase::CompanyVoice.get(account.reload)).to include('tone' => 'formal', 'signature' => '— Equipo')
    expect(Motor2::Config.new(TrackingTemplate.find_by(name: 'Vendedor IA')).tone).to eq('usted')
    expect(changes.pluck('area')).not_to include('company_tone')

    CrmBuilder::Undo.new(blueprint.reload).call
    expect(AgentBase::CompanyVoice.get(account.reload)).to include('tone' => '', 'signature' => '— Equipo')
  end
end
