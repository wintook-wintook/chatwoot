# frozen_string_literal: true

require 'rails_helper'

# 2026-12-07 — un tipo de equipo o de unidad que la cuenta YA tiene no prende su módulo: si lo apagó, se queda apagado.
RSpec.describe CrmBuilder::Diff do
  let(:snapshot) { { 'modules' => { 'workshop' => false, 'unit_sales' => false }, 'equipment_types' => ['vehicle'], 'unit_types' => [] } }

  def module_changes(plan) = described_class.new(snapshot, plan).changes.select { |c| c['area'] == 'modules' }

  it 'el que ya tiene no prende el Taller' do
    plan = { 'modules' => { 'workshop' => false }, 'equipment_types' => ['vehicle'] }
    expect(module_changes(plan)).to be_empty
  end

  it 'uno nuevo sí lo prende' do
    plan = { 'modules' => { 'workshop' => false }, 'equipment_types' => %w[vehicle computer] }
    expect(module_changes(plan).pluck('key', 'action')).to eq([%w[workshop on]])
  end
end
