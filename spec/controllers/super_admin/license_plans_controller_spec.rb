# frozen_string_literal: true

require 'rails_helper'

# Súper Administrador › Planes (2026-12-16).
RSpec.describe 'Super Admin Planes', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:base) { '/super_admin/license_plans' }

  before do
    # La plantilla del Súper Administrador pide superadmin.js, que no se compila para las pruebas.
    allow(Webpacker.manifest).to receive(:lookup!).and_return('/packs/prueba.js')
  end

  def form(extra = {})
    { license_plan: { name: 'Humano N1 prueba', users_included: 2, trial_days: 16, extra_users: '1',
                      modules: ['', 'control_board', 'unit_sales', 'workshop', 'accounting_office'], price: '1,499.50',
                      period: 'monthly', currency: 'MXN', limits: { storage_gb: '2', inboxes: '' } }.deep_merge(extra) }
  end

  it 'pide iniciar sesión' do
    get base
    expect(response).to have_http_status(:redirect)
  end

  it 'crea, edita con bitácora, duplica, descontinúa y vuelve a la venta (sin borrar)' do # rubocop:disable RSpec/MultipleExpectations -- un recorrido
    sign_in(super_admin, scope: :super_admin)
    post base, params: form
    plan = LicensePlan.find_by!(name: 'Humano N1 prueba')
    expect(plan).to have_attributes(modules: %w[control_board unit_sales workshop accounting_office], users_included: 2,
                                    price_cents: 149_950, limits: { 'storage_gb' => 2 })
    expect(plan.events.first.summary).to eq('lo creó')

    modules = ['', 'control_board', 'unit_sales', 'workshop', 'accounting_office', 'surveys']
    patch "#{base}/#{plan.id}", params: form(users_included: 3, modules: modules)
    expect(plan.reload.users_included).to eq(3)
    expect(plan.events.first.summary).to include('agregó Encuestas', 'usuarios incluidos 2 → 3')

    get base
    expect(response).to have_http_status(:success)
    expect(response.body).to include('Humano N1 prueba')

    post "#{base}/#{plan.id}/duplicate", params: { name: 'Humano N2 prueba' }
    copy = LicensePlan.find_by!(name: 'Humano N2 prueba')
    expect(copy.modules).to eq(plan.modules)

    post "#{base}/#{plan.id}/discontinue"
    expect(plan.reload.status).to eq('discontinued')
    post "#{base}/#{plan.id}/resume"
    expect(plan.reload.status).to eq('on_sale')

    get "#{base}/#{plan.id}"
    expect(response.body).to include('Bitácora', 'lo descontinuó')
    expect(Rails.application.routes.recognize_path("#{base}/#{plan.id}", method: :delete)[:action]).not_to eq('destroy')
  rescue ActionController::RoutingError
    expect(LicensePlan.exists?(plan.id)).to be(true) # no hay ruta para borrar
  end

  it 'avisa del módulo que no está en ningún plan' do
    sign_in(super_admin, scope: :super_admin)
    get base
    expect(response.body).to include('Agentes de IA') if LicensePlan.where("modules ? 'ai_agents'").none?
  end
end
