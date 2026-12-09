# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas — la pieza «Tipos de cita» del Constructor: arma el tipo con sus servicios y quién atiende (por
# nombre), prende Agenda avanzada solo con página de reservas, no toca un tipo que ya existe y deshacer lo quita.
RSpec.describe CrmBuilder::Apply do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Mariana Duarte') }
  let!(:ana) { create(:user, account: account, role: :agent, name: 'Ana López') }
  let!(:facial) { CatalogItem.create!(account: account, name: 'Limpieza facial', kind: 'service', duration_minutes: 60, price: 500) }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }

  def plan_with(types)
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'appointment_types' => types))
    blueprint.reload
  end

  def changes = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account).call, blueprint.data).changes

  it 'arma el tipo con lo que encuentra, avisa lo que no y deshacer lo quita' do
    Kontrolya::Modules.new(account).set_enabled!('booking_pro', false)
    plan_with([{ 'name' => 'Facial', 'minutes' => 60, 'services' => ['limpieza facial', 'Masaje'], 'hosts' => %w[Ana Laura] }])
    expect(changes.pluck('label')).to include('Tipo de cita «Facial» (dura lo de sus servicios, con Ana, Laura)')
    expect(changes.pluck('area')).not_to include('modules')

    described_class.new(blueprint, admin).call
    type = AppointmentType.find_by(account_id: account.id, name: 'Facial')
    expect(type.catalog_item_ids).to eq([facial.id])
    expect(type.duration_mode).to eq('services')
    expect(type.host_ids).to eq([ana.id])
    expect(AccountBlueprint.last_built(account).result['skipped'].join).to include('Masaje, Laura')

    CrmBuilder::Undo.new(AccountBlueprint.last_built(account)).call
    expect(AppointmentType.exists?(type.id)).to be(false)
  end

  it 'con página de reservas prende Agenda avanzada' do
    Kontrolya::Modules.new(account).set_enabled!('booking_pro', false)
    plan_with([{ 'name' => 'Uñas', 'public' => true }])
    expect(changes).to include(include('area' => 'modules', 'key' => 'booking_pro', 'action' => 'on'))

    described_class.new(blueprint, admin).call
    expect(AppointmentType.find_by(account_id: account.id, name: 'Uñas').public).to be(true)
    expect(account.reload.capability?(:booking_pro)).to be(true)
  end

  it 'un tipo con el mismo nombre se queda como está' do
    AppointmentType.create!(account: account, name: 'Facial', minutes: 30)
    plan_with([{ 'name' => 'facial', 'minutes' => 90, 'public' => true }])
    expect(changes).to be_empty
  end

  it 'el agente que agenda queda con su tipo de cita y cómo la ofrece (la liga con página de reservas)' do
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data,
                                                   'appointment_types' => [{ 'name' => 'Facial', 'services' => ['Limpieza facial'],
                                                                             'hosts' => ['Ana'], 'public' => true }],
                                                   'agents' => [{ 'kind' => 'prospects', 'name' => 'Recepción IA', 'objective' => 'appointment',
                                                                  'appointment_type' => 'facial', 'appointment_offer' => 'link' }]))
    described_class.new(blueprint.reload, admin).call
    agent = TrackingTemplate.find_by(account_id: account.id, name: 'Recepción IA')
    type = AppointmentType.find_by(account_id: account.id, name: 'Facial')
    expect(agent.motor2['booking']).to eq('appointment_type_id' => type.id, 'offer' => 'link')
    expect(Motor2::Config.new(agent).skill('appointments')).to include('offer' => 'link', 'booking_url' => end_with(type.public_path))
  end
end
