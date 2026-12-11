# frozen_string_literal: true

require 'rails_helper'

# Después de construir (2026-12-07): el plano nuevo trae los módulos como quedaron y la plática dice que ya se construyó;
# «Construir» solo apaga un módulo que el Administrador apagó a mano en el plano.
RSpec.describe CrmBuilder::Apply do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Mariana') }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }
  let(:modules) { Kontrolya::Modules.new(account) }

  def changes_of(draft) = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account).call, draft.data).changes

  before do
    Kontrolya::Modules.keys.each { |key| modules.set_enabled!(key, false) } # rubocop:disable Style/HashEachMethods
    blueprint.update!(data: CrmBuilder::Plan.from_snapshot(CrmBuilder::Snapshot.new(account).call))
  end

  it 'el plano nuevo ya no apaga lo que prendió y la plática dice que ya quedó' do
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'appointment_types' => [{ 'name' => 'Demo', 'public' => true }]))
    draft = described_class.new(blueprint.reload, admin).call
    expect(account.reload.capability?(:booking_pro)).to be(true)
    expect(changes_of(draft)).to be_empty
    expect(draft.messages.last['content']).to include('ya quedó construido').and include('Demo')
  end

  it 'un módulo que se prendió después en Ajustes no se apaga; uno apagado a mano en el plano, sí' do
    modules.set_enabled!('workshop', true)
    expect(changes_of(blueprint.reload)).to be_empty

    blueprint.update!(data: CrmBuilder::Plan.normalize(blueprint.data.merge('modules_off' => ['workshop'])))
    expect(changes_of(blueprint.reload).pluck('action', 'key')).to eq([%w[off workshop]])
  end
end
