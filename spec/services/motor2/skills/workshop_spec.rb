# frozen_string_literal: true

require 'rails_helper'

# «Atención a clientes» › Taller (Motor2::Skills::Workshop): cómo va su equipo, la entrada, el kilometraje y la
# garantía. OpenAI no se llama: las herramientas se llaman directo.
RSpec.describe Motor2::Skills::Workshop do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:mechanic) { create(:user, account: account, role: :agent, name: 'Tomás Taller') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:other) { create(:contact, account: account, name: 'Otro Cliente') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:workshop) { { 'user_id' => mechanic.id, 'pickup' => 'L-V 9 a 18, Av. Juárez 10' } }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Clientes', enabled: true, inbox_ids: [inbox.id],
                                           settings: { 'areas' => { 'support' => { 'on' => true } }, 'workshop' => workshop } },
                                user: admin).save
  end
  let(:tracking) do
    create(:contact_tracking, account: account, contact: contact, inbox: inbox, conversation: conversation, tracking_template: agent)
  end
  let(:state) { Motor2::State.new }
  let(:runner) { Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation, tracking: tracking) }
  let(:order) { take_in('ABC-123', contact, promised_at: 1.day.from_now) }

  def vehicle = EquipmentType.find_by(account_id: account.id, preset: 'vehicle')

  def take_in(plate, owner, promised_at:)
    Workshop::Reception.new(account, admin, { contact_id: owner.id, notify: false, meter_value: 45_000,
                                              asset: { equipment_type_id: vehicle.id, identifier: plate },
                                              answers: { fuel: '1/2' }, reported_fault: 'Frenos', promised_at: promised_at.iso8601 })
                       .call[:order]
  end

  def tool(name, args = {}) = runner.send(:tool, name, args.stringify_keys)

  def decision = runner.instance_variable_get(:@decision)

  before do
    account.enable_features!('case_work_order')
    Workshop::Setup.new(account, presets: %w[vehicle]).call
    runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
  end

  it 'con el taller activo trae la habilidad, el área «Taller» y a quién se pasa' do
    function = Motor2::Config.new(agent.reload).function
    expect(function.areas.pluck('key')).to include('workshop')
    expect(function.handoff_target('workshop')).to eq(user_id: mechanic.id, team_id: nil)
    skill = Motor2::Skills.for(runner).find { |s| s.key == 'workshop' }
    expect(skill.instructions).to include('estado_equipo', 'Av. Juárez 10')
    expect(skill.tools.map { |t| t.dig(:function, :name) }).to eq(%w[estado_equipo anotar_lectura reportar_garantia])
  end

  it 'es un área de «Qué atiende»: sus ejemplos y reglas van al clasificador, y apagada no atiende nada' do
    agent.update!(motor2: agent.motor2.deep_merge('answers' => { 'workshop' => Motor2::Functions::CustomerWorkshop.sanitize(
      'examples_yes' => ['¿Ya quedó mi montacargas?'], 'rules' => 'No des diagnósticos por chat'
    ) }))
    area = Motor2::Config.new(agent.reload).function.area('workshop')
    expect(area).to include('title' => 'Taller', 'examples_yes' => ['¿Ya quedó mi montacargas?'], 'rules' => 'No des diagnósticos por chat')

    agent.update!(motor2: agent.motor2.deep_merge('answers' => { 'workshop' => { 'on' => false } }))
    fresh = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation, tracking: tracking)
    expect(fresh.config.function.areas.pluck('key')).not_to include('workshop')
    expect(Motor2::Skills.for(fresh).map(&:key)).not_to include('workshop')
  end

  it 'sin taller activo no hay habilidad ni área' do
    Workshop::Setup.case_type_for(account).update!(retired_at: Time.current)
    function = Motor2::Config.new(agent.reload).function
    expect(function.areas.pluck('key')).not_to include('workshop')
    fresh = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation, tracking: tracking)
    expect(Motor2::Skills.for(fresh).map(&:key)).not_to include('workshop')
  end

  it 'dice cómo va su equipo y nunca da datos de un equipo ajeno' do
    order.part_orders.create!(account: account, description: 'Balatas', expected_on: 2.days.from_now.to_date)
    take_in('XYZ-999', other, promised_at: 1.day.from_now)

    result = tool('estado_equipo', equipo: 'abc 123')
    row = result[:equipos].sole
    expect(row).to include(folio: order.folio, equipo: 'Vehículo · ABC-123', fecha_promesa_vencida: false)
    expect(row[:refacciones_pendientes]).to include('Balatas')
    expect(row[:liga_para_seguirlo]).to include('/servicio/')
    expect(decision).to be_nil

    expect(tool('estado_equipo', equipo: 'XYZ-999')).to eq(nota: described_class::NOT_FOUND)
  end

  it 'si la fecha promesa ya pasó, lo pasa a la persona del taller' do
    order.update_columns(due_at: 2.hours.ago) # rubocop:disable Rails/SkipsModelValidations
    result = tool('estado_equipo')
    expect(result[:nota]).to include('La fecha promesa ya pasó')
    expect(decision.first).to eq('handoff')
    expect(state['handoff_area']).to eq('workshop')
  end

  it 'anota el kilometraje y pide confirmar si es menor' do
    order
    expect(tool('anotar_lectura', equipo: 'ABC123', valor: 46_200)).to include(ok: true)
    reading = EquipmentReading.where(customer_asset_id: order.customer_asset_id).recent_first.first
    expect([reading.value.to_i, reading.source]).to eq([46_200, 'whatsapp'])

    expect(tool('anotar_lectura', equipo: 'ABC123', valor: 1000)[:error]).to include('confírmaselo')
    expect(tool('anotar_lectura', equipo: 'ABC123', valor: 1000, confirmado: true)).to include(ok: true)
  end

  it 'reclamo de garantía: nota en la orden anterior y pasa al taller' do
    order.update_columns(status: CaseTicket.statuses['closed'], closed_at: 1.day.ago, # rubocop:disable Rails/SkipsModelValidations
                         metadata: order.metadata.to_h.merge('warranty' => { 'until_on' => 1.month.from_now.to_date.iso8601 }))
    result = tool('reportar_garantia', equipo: 'ABC-123', falla: 'Rechinan otra vez los frenos')
    expect(result).to include(en_garantia: true, folio: order.folio)
    expect(order.case_events.where(event_type: :internal_note).last.payload['content']).to include('Rechinan otra vez')
    expect(decision.first).to eq('handoff')
  end

  describe 'entrada al taller' do
    let(:workshop) { { 'booking' => true, 'booking_user_ids' => [mechanic.id] } }

    before { UserCalendarIntegration.create!(account: account, user: mechanic, google_email: 't@x.com', tokens: {}) }

    it 'agenda con el taller: registra el equipo nuevo y lo deja anotado para la cita' do
      appointments = Motor2::Config.new(agent.reload).skill(:appointments)
      expect(appointments).to include('on' => true, 'kind' => 'oficina', 'user_ids' => [mechanic.id])

      runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
      result = tool('registrar_equipo', identificador: 'nue-001', tipo: 'Vehículo', marca: 'Nissan', lectura: 30_000, falla: 'Afinación')
      expect(result).to include(ok: true)
      asset = CustomerAsset.find_by_identifier(account, 'NUE001')
      expect([asset.contact_id, asset.meter_value.to_i]).to eq([contact.id, 30_000])
      expect(state['workshop_entry']).to include('Vehículo · nue-001', 'Afinación')
    end

    it 'una placa de otro cliente no se le liga' do
      take_in('XYZ-999', other, promised_at: 1.day.from_now)
      runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
      tool('registrar_equipo', identificador: 'XYZ-999', falla: 'Ruido')
      expect(CustomerAsset.find_by_identifier(account, 'XYZ999').contact_id).to eq(other.id)
      expect(state['workshop_entry']).to include('XYZ-999', 'Ruido')
    end
  end
end
