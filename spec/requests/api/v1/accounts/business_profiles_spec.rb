# frozen_string_literal: true

require 'rails_helper'

# Ajustes › Tu empresa (Plan-Organizador-Sectores): sector y capacidades, solo administradores.
RSpec.describe 'Business profile API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/business_profile" }

  def caps = response.parsed_body['capabilities'].index_by { |c| c['key'] }

  describe 'prender el módulo Taller' do
    def toggle(enabled)
      post "#{url}/toggle_module", params: { module: 'workshop', enabled: enabled }, headers: admin.create_new_auth_token, as: :json
      response.parsed_body['workshop']
    end

    it 'lo deja activo sin plantillas; apagar no borra y prender otra vez no duplica' do
      expect(toggle(false)).to eq('active' => false, 'equipment_types' => 0)
      expect(toggle(true)).to eq('active' => true, 'equipment_types' => 0)
      type = Workshop::Setup.case_type_for(account)
      toggle(false)
      toggle(true)
      expect(account.case_types.where(name: 'Servicio en taller').pluck(:id)).to eq([type.id])
    end

    it 'la cuenta que ya lo tenía prendido no cambia sola, tampoco al mover otro módulo' do
      post "#{url}/toggle_module", params: { module: 'surveys', enabled: false }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['workshop']).to eq('active' => false, 'equipment_types' => 0)
    end
  end

  it 'solo administradores' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'muestra los sectores visibles; los congelados no se eligen' do
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['sector']).to eq('general')
    expect(response.parsed_body['sectors'].pluck('key')).to include('technical_service', 'trading')
    expect(response.parsed_body['sectors'].pluck('key')).not_to include('unit_sales')

    patch url, params: { sector: 'unit_sales' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:bad_request)
  end

  it 'la empresa prende o apaga una capacidad, prende con lo que necesita y vuelve a «sin elegir»' do
    patch url, params: { capabilities: { workshop: false } }, headers: admin.create_new_auth_token, as: :json
    expect(caps['workshop']).to include('on' => false, 'source' => 'company')
    expect(caps['contracts']).to include('on' => true, 'role' => 'general', 'source' => 'general')

    patch url, params: { capabilities: { workshop: true } }, headers: admin.create_new_auth_token, as: :json
    expect(caps['workshop']).to include('on' => true, 'source' => 'company')
    expect(caps['equipment']['on']).to be(true)

    patch url, params: { capabilities: { workshop: nil } }, headers: admin.create_new_auth_token, as: :json
    expect(caps['workshop']).to include('on' => true, 'source' => 'default')
  end

  it 'el sector ya no cambia lo prendido' do
    patch url, params: { sector: 'trading' }, headers: admin.create_new_auth_token, as: :json
    expect(caps['equipment']['on']).to be(true)
    expect(response.parsed_body['sector_pending']).to be(false)
  end

  it 'Uso interno: marca exactamente las organizaciones elegidas' do
    own = account.organizations.create!(name: 'Mi empresa')
    branch = account.organizations.create!(name: 'Sucursal Norte')
    client = account.organizations.create!(name: 'Cliente SA')
    patch url, params: { internal_org_ids: [own.id, branch.id] }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['internal_orgs'].pluck('name')).to eq(['Mi empresa', 'Sucursal Norte'])
    patch url, params: { internal_org_ids: [own.id] }, headers: admin.create_new_auth_token, as: :json
    expect([own, branch, client].map { |o| o.reload.internal_use }).to eq([true, false, false])
    expect(account.reload.internal_org_ids).to eq([own.id])
  end

  it 'las generales no se apagan' do
    patch url, params: { capabilities: { collections: false } }, headers: admin.create_new_auth_token, as: :json
    expect(caps['collections']['on']).to be(true)
    expect(account.reload.custom_attributes.dig('kontrolya', 'capabilities').to_h).not_to have_key('collections')
  end

  it 'el súper administrador ve los módulos y la cuenta trae sus capacidades' do
    expect(account.reload.kontrolya_profile).to include('Módulos:', 'Taller')
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['capabilities']).to include('workshop', 'contracts')
  end

  it 'módulos: el administrador activa la prueba una vez; la capacidad se prende; otro rol no' do
    allow(Kontrolya::Modules).to receive(:licensing?).and_return(true)
    account.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'general', 'modules' => {} } })
    get url, headers: admin.create_new_auth_token, as: :json
    taller = response.parsed_body['modules'].find { |m| m['key'] == 'workshop' }
    expect(taller).to include('state' => 'off', 'can_trial' => true)
    expect(caps['workshop']).to include('on' => false, 'module' => 'workshop', 'module_open' => false)

    post "#{url}/start_trial", params: { module: 'workshop' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
    post "#{url}/start_trial", params: { module: 'workshop' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['modules'].find { |m| m['key'] == 'workshop' }).to include('state' => 'trial', 'can_trial' => false)
    expect(caps['workshop']['on']).to be(true)
    post "#{url}/start_trial", params: { module: 'workshop' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'módulos: el administrador activa con código, lo apaga y lo prende' do
    allow(Kontrolya::Modules).to receive(:licensing?).and_return(true)
    account.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'general', 'modules' => {} } })
    code = Kontrolya::Modules.new(account).generate_code!(:accounting_office)
    post "#{url}/redeem_code", params: { code: 'KYA-MALO' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    post "#{url}/redeem_code", params: { code: code }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['modules'].find { |m| m['key'] == 'accounting_office' }).to include('state' => 'active', 'enabled' => true)

    post "#{url}/toggle_module", params: { module: 'accounting_office', enabled: false }, headers: admin.create_new_auth_token, as: :json
    expect(caps['obligations']['on']).to be(false)
    post "#{url}/toggle_module", params: { module: 'accounting_office', enabled: true }, headers: admin.create_new_auth_token, as: :json
    expect(caps['obligations']['on']).to be(true)
  end

  it 'módulos sin cobro de licencias: vienen prendidos, el administrador los apaga; no hay prueba' do
    account.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'general', 'modules' => {} } })
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('module_licensing' => false)
    expect(response.parsed_body['modules'].find { |m| m['key'] == 'workshop' }).to include('state' => 'active', 'enabled' => true,
                                                                                           'can_trial' => false)
    post "#{url}/toggle_module", params: { module: 'workshop', enabled: false }, headers: admin.create_new_auth_token, as: :json
    expect(caps['workshop']['on']).to be(false)
  end
end
