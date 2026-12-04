# frozen_string_literal: true

require 'rails_helper'

# Plan-Servicio-Taller-Equipos T7 — la IA y el taller: Dali encuentra el equipo por sus placas y lista lo que espera
# refacción; Atención a clientes sabe en qué va su equipo; Atención a prospectos pide los datos del equipo.
RSpec.describe 'Workshop AI' do # rubocop:disable RSpec/DescribeClass -- toca a Dali y a dos agentes
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:tools) { Assistant::Tools.new(account: account, user: admin, grant: Access::Grant.new(nil, nil), zone: Time.zone) }
  let(:order) do
    Workshop::Reception.new(account, admin, { contact_id: contact.id, notify: false, meter_value: 45_000,
                                              asset: { equipment_type_id: vehicle.id, identifier: 'ABC-123' },
                                              answers: { fuel: '1/2' }, reported_fault: 'Frenos', promised_at: 1.day.from_now.iso8601 })
                       .call[:order]
  end

  def vehicle = EquipmentType.find_by(account_id: account.id, preset: 'vehicle')

  before do
    account.enable_features!('case_work_order')
    Workshop::Setup.new(account, presets: %w[vehicle]).call
    order.part_orders.create!(account: account, description: 'Balatas', expected_on: 2.days.from_now.to_date)
    Workshop::Flow.move!(order, 'waiting_on_third_party', reason: 'Esperando balatas')
  end

  it 'Dali encuentra el equipo por sus placas y lista lo que espera refacción' do
    found = tools.call('find_equipment', { 'identifier' => 'abc 123' })[:result]
    expect(found).to include(found: true, owner: 'Mario Duarte', meter: 45_000.0)
    expect(found[:open_order]).to include(stage: 'Esperando refacción', waiting_parts: ['Balatas'])

    listed = tools.call('workshop_orders', { 'filter' => 'waiting_parts' })[:result]
    expect(listed[:orders].sole).to include(folio: order.folio, identifier: 'ABC-123')
    expect(tools.call('workshop_orders', { 'filter' => 'waiting_parts', 'min_days' => 3 })[:result][:total]).to eq(0)
  end

  it 'Atención a clientes sabe en qué va su equipo; prospectos pide los datos según el tipo' do
    line = Motor2::CustomerContext.lines(contact).last
    expect(line).to include('SUS EQUIPOS EN EL TALLER', 'Vehículo · ABC-123', 'Esperando refacción', 'Balatas')

    agent = Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, settings: {} }, user: admin).save
    prompt = Motor2::Config.new(agent.reload).function.prompt
    expect(prompt).to include('EQUIPOS QUE RECIBIMOS', '- Vehículo: Placas, marca, modelo')
  end
end
