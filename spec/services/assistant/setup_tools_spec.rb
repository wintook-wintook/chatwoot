# frozen_string_literal: true

require 'rails_helper'

# «Arma tu cuenta con Dali»: tipos de caso con las etapas del negocio y motivos de cierre.
RSpec.describe Assistant::SetupTools do
  let(:account) { create(:account, locale: 'es') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:admin) { Access::Grant.new(nil, nil) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:args) do
    { 'case_types' => [{ 'name' => 'Venta de paneles', 'case_class' => 'commercial',
                         'stages' => ['Contacto', 'Visita técnica', 'Cotización', 'Negociación', 'Cierre', 'Ganada'] },
                       { 'name' => 'Instalación', 'case_class' => 'work_order', 'stages' => ['Por agendar', 'Instalando'] }],
      'lost_reasons' => ['Precio', 'Tiempo de entrega'], 'retire_defaults' => true }
  end

  it 'propone con una tarjeta y, al confirmar, crea los tipos con sus etapas y cubre todos los estados' do # rubocop:disable RSpec/MultipleExpectations
    proposal = tools.call('propose_account_setup', args)[:proposal]
    expect(proposal['type']).to eq('account_setup')
    expect(proposal['labels']['rows'].first).to eq(['Venta de paneles (ventas)', 'Contacto → Visita técnica → Cotización → Negociación'])
    expect(CaseType.where(account: account, name: 'Venta de paneles')).to be_empty # la propuesta no hace nada

    result = executor.call('account_setup', proposal['payload'])
    expect(result['label']).to include('2 tipos de caso')

    sale = account.case_types.find_by!(name: 'Venta de paneles')
    labels = sale.case_type_columns.ordered.pluck(:label)
    expect(labels.first(4)).to eq(['Contacto', 'Visita técnica', 'Cotización', 'Negociación'])
    expect(labels).to include('Ganada', 'Perdida')
    expect(sale.case_type_columns.flat_map(&:statuses).uniq).to match_array(CaseTicket.statuses.keys)

    expect(account.case_outcome_reasons.where(outcome: 'lost').pluck(:label)).to include('Tiempo de entrega')
    expect(account.case_outcome_reasons.where(outcome: 'lost', label: 'Precio').count).to eq(1) # no repite
    expect(account.case_types.active.pluck(:name)).not_to include('Soporte') # los de fábrica sin casos se retiran
  end

  it 'la misma propuesta dos veces en un turno deja una sola tarjeta' do
    expect(tools.call('propose_account_setup', args)[:proposal]).to be_present
    second = tools.call('propose_account_setup', args)
    expect(second[:proposal]).to be_nil
    expect(second[:result]).to include(already_proposed: true)
  end

  it 'no repite un tipo que ya existe' do
    account.case_types.create!(name: 'Instalación')
    expect(tools.call('propose_account_setup', args)[:result][:error]).to include('Ya hay un tipo de caso llamado «Instalación»')
  end

  it 'solo administradores' do
    au = account.account_users.find_by(user: user)
    au.update!(role: :agent)
    agent_grant = Access::Grant.for(au)
    agent_tools = Assistant::Tools.new(account: account, user: user, grant: agent_grant, zone: Time.zone)
    expect(agent_tools.call('propose_account_setup', args)[:result][:error]).to include('administrador')

    agent_executor = Assistant::Executor.new(account: account, user: user, grant: agent_grant, zone: Time.zone)
    expect { agent_executor.call('account_setup', { 'types' => args['case_types'] }) }.to raise_error(Assistant::Executor::Refused)
  end

  # 2026-12-07 — armar o cambiar la cuenta es de Dali · Constructor: el asistente abre su pantalla con el pedido.
  it 'Dali, el asistente, ya no arma la cuenta: abre el Constructor con el pedido ya escrito' do
    names = Assistant::Tools.definitions.map { |d| d.dig(:function, :name) }
    expect(names).to include('open_builder')
    expect(names).not_to include('propose_account_setup')

    out = tools.call('open_builder', { 'pedido' => 'quiero que mis clientes vean el avance' })
    expect(out[:navigate]).to eq("/app/accounts/#{account.id}/constructor?pedir=quiero%20que%20mis%20clientes%20vean%20el%20avance")
  end

  it 'a quien no es administrador no le abre el Constructor' do
    au = account.account_users.find_by(user: user)
    au.update!(role: :agent)
    agent_tools = Assistant::Tools.new(account: account, user: user, grant: Access::Grant.for(au), zone: Time.zone)
    out = agent_tools.call('open_builder', { 'pedido' => 'un proceso nuevo' })
    expect(out[:navigate]).to be_nil
    expect(out[:result][:error]).to include('administrador')
  end

  it 'subir su inventario de un Excel no abre el Constructor: regresa la guía; armar la cuenta sí' do
    tools.turn = { question: 'necesito agregar un inventario de autos que tengo en un excel' }
    out = tools.call('open_builder', { 'pedido' => 'agregar inventario' })
    expect(out[:navigate]).to be_nil
    expect(out[:result][:guides].first[:key]).to eq('venta_de_unidades')

    tools.turn = { question: 'hoy llevo todo en excel, arma mi cuenta para un taller' }
    expect(tools.call('open_builder', { 'pedido' => 'arma mi cuenta' })[:navigate]).to include('/constructor')
  end
end
