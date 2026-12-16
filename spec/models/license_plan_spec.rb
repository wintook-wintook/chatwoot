# frozen_string_literal: true

require 'rails_helper'

# Planes de licencia (2026-12-16): catálogo; nunca se borran, se descontinúan.
RSpec.describe LicensePlan do
  # La base de pruebas es la de desarrollo: puede haber planes (p. ej. un «Max» para cuentas nuevas).
  before { described_class.where(default_for_new: true).update_all(default_for_new: false) } # rubocop:disable Rails/SkipsModelValidations

  def plan!(attrs = {})
    described_class.create!({ name: "Plan #{SecureRandom.hex(3)}", users_included: 2 }.merge(attrs))
  end

  it 'arma la clave del nombre y ya no la cambia' do
    plan = plan!(name: 'Humano N1 prueba')
    expect(plan.key).to start_with('humano_n1_prueba')
    plan.update!(name: 'Humano Nivel 1')
    expect(plan.reload.key).to start_with('humano_n1_prueba')
  end

  it 'solo guarda módulos que existen, en el orden del catálogo, y trae 16 días de prueba' do
    plan = plan!(modules: %w[workshop nada control_board])
    expect(plan.modules).to eq(%w[control_board workshop])
    expect(plan.trial_days).to eq(16)
  end

  it 'no se borra' do
    plan = plan!
    expect(plan.destroy).to be(false)
    expect(described_class.exists?(plan.id)).to be(true)
  end

  it 'solo uno es el plan para cuentas nuevas' do
    first = plan!(default_for_new: true)
    second = described_class.new(name: 'Max prueba', users_included: 5, default_for_new: true)
    second.save_with_default!
    expect(first.reload.default_for_new).to be(false)
    expect(described_class.default_for_new).to eq(second)
  end

  it 'descontinuado deja de ser el de cuentas nuevas; cortesía no tiene precio' do
    plan = plan!(default_for_new: true, price_cents: 50_000)
    plan.update!(status: 'discontinued', free: true)
    expect(plan.reload).to have_attributes(default_for_new: false, price_cents: nil, price: nil)
  end

  it 'duplica como nuevo plan a la venta, con su propia clave' do
    plan = plan!(modules: %w[surveys], status: 'discontinued', limits: { 'storage_gb' => '5', 'inboxes' => '' })
    copy = plan.duplicate('Copia prueba')
    copy.save!
    expect(copy).to have_attributes(modules: %w[surveys], status: 'on_sale', limits: { 'storage_gb' => 5 })
    expect(copy.key).not_to eq(plan.key)
  end

  it 'no pasa a sí mismo al terminar la prueba' do
    plan = plan!
    plan.next_plan_id = plan.id
    expect(plan).not_to be_valid
  end
end
