# frozen_string_literal: true

require 'rails_helper'

# Migración CRM Zeus F1/F2 — la organización de Kontrolya con los campos de CRM Zeus: fiscales, crédito, estatus,
# subcatálogos (crm_lookups), giro por catálogo, nombre único y domicilios.
RSpec.describe 'Organizations API: campos de CRM Zeus' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:base)    { "/api/v1/accounts/#{account.id}/organizations" }
  let(:zone)    { CrmLookup.create!(account: account, kind: :zone, name: 'Norte') }
  let(:rating)  { CrmLookup.create!(account: account, kind: :rating, name: 'AAA') }
  let(:org)     { Organization.create!(account: account, name: 'Acme') }

  def patch_org(attrs)
    patch "#{base}/#{org.id}", params: { organization: attrs }, headers: admin.create_new_auth_token, as: :json
    response.parsed_body
  end

  it 'guarda los datos fiscales, de crédito y la clasificación, y quién la cambió' do
    body = patch_org(key: 'C-001', legal_name: 'Acme SA de CV', cfdi_use: 'G03', sat_payment_form: '03',
                     credit_limit: 50_000, status: 'delinquent', suspension_reason: 'Debe 3 facturas', zone_id: zone.id,
                     respect_seller: true)
    org_json = body['organization']
    expect(org_json).to include('key' => 'C-001', 'legal_name' => 'Acme SA de CV', 'cfdi_use' => 'G03', 'credit_limit' => 50_000.0,
                                'status' => 'delinquent', 'respect_seller' => true, 'zone' => { 'id' => zone.id, 'name' => 'Norte' })
    expect(org.reload.updated_by).to eq(admin)
  end

  it 'una lista solo acepta opciones de su tipo' do
    body = patch_org(zone_id: rating.id)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(body['error']).to include('no es de esa lista')
  end

  it 'el giro escrito va al catálogo «Giro» sin repetirse' do
    patch_org(industry_name: 'Comercio')
    other = Organization.create!(account: account, name: 'Beta', industry_name: 'comercio')
    expect(other.industry).to eq(org.reload.industry)
    expect(CrmLookup.where(account: account, kind: :industry).count).to eq(1)
  end

  it 'el nombre no se repite, salvo «público en general»' do
    org
    expect(Organization.new(account: account, name: 'ACME').valid?).to be(false)
    2.times { Organization.create!(account: account, name: 'Ana', kind: :general_public) }
  end

  it 'domicilio y consignatarios: uno factura, el domicilio no se borra' do
    url = "#{base}/#{org.id}/addresses"
    post url, params: { address: { street: 'Juárez', is_primary: true, for_billing: true } }, headers: admin.create_new_auth_token, as: :json
    home = response.parsed_body['address']
    expect(home).to include('consignee_name' => 'Acme', 'is_primary' => true)

    post url, params: { address: { consignee_name: 'Bodega', for_billing: true } }, headers: admin.create_new_auth_token, as: :json
    expect(org.addresses.where(for_billing: true).pluck(:consignee_name)).to eq(['Bodega'])

    delete "#{url}/#{home['id']}", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    get "#{base}/#{org.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('organization', 'addresses').size).to eq(2)
  end

  it 'condiciones de pago con pronto pago y parcialidades que suman 100 %' do
    url = "/api/v1/accounts/#{account.id}/payment_terms"
    post url, params: { payment_term: { name: '50/50', early_payment_discount_percent: 2, early_payment_days: 10,
                                        installments_attributes: [{ days: 0, percent: 50 }, { days: 30, percent: 40 }] } },
              headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post url, params: { payment_term: { name: '50/50', early_payment_discount_percent: 2, early_payment_days: 10,
                                        installments_attributes: [{ days: 0, percent: 50 }, { days: 30, percent: 50 }] } },
              headers: admin.create_new_auth_token, as: :json
    term = response.parsed_body['payment_terms'].find { |t| t['name'] == '50/50' }
    expect(term).to include('early_payment_discount_percent' => 2.0, 'early_payment_days' => 10)
    expect(term['installments'].pluck('days', 'percent')).to eq([[0, 50.0], [30, 50.0]])
  end

  it 'Dali ve los datos comerciales de la organización del contacto' do
    org.update!(legal_name: 'Acme SA', status: 'delinquent', credit_limit: 1000, owner: admin)
    expect(org.assistant_brief).to include(legal_name: 'Acme SA', status: 'morosa', credit_limit: 1000.0, seller: admin.name)
  end
end
