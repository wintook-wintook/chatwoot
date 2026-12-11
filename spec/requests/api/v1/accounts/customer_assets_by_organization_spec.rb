# frozen_string_literal: true

require 'rails_helper'

# Equipos de la organización sin contacto (2026-12-07): se dan de alta desde la organización, se les cambia o quita el
# contacto (solo por uno de ella) y al borrar el contacto se quedan en la empresa.
RSpec.describe 'Equipos por organización' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Hotel Sol') }
  let(:juan) { create(:contact, account: account, name: 'Juan', organization: organization) }
  let(:ajeno) { create(:contact, account: account, name: 'Ajeno') }
  let(:base) { "/api/v1/accounts/#{account.id}/customer_assets" }
  let(:headers) { admin.create_new_auth_token }

  it 'se da de alta sin contacto desde la organización y sale en ella, no en un contacto' do
    post base, params: { customer_asset: { organization_id: organization.id, name: 'Chiller' } }, headers: headers, as: :json
    expect(response).to have_http_status(:created)
    asset = CustomerAsset.last
    expect(asset.contact_id).to be_nil

    get base, params: { organization_id: organization.id }, headers: headers
    expect(response.parsed_body['customer_assets'].pluck('name', 'organization_name')).to eq([['Chiller', 'Hotel Sol']])
    get base, params: { contact_id: juan.id }, headers: headers
    expect(response.parsed_body['customer_assets']).to be_empty
    get base, headers: headers
    expect(response.parsed_body['customer_assets']).to be_empty
  end

  it 'sin contacto ni organización no se guarda' do
    post base, params: { customer_asset: { name: 'Huérfano' } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'se le pone, cambia o quita el contacto, solo uno de la organización' do
    asset = CustomerAsset.create!(account: account, organization: organization, name: 'Chiller')
    patch "#{base}/#{asset.id}", params: { customer_asset: { contact_id: juan.id } }, headers: headers, as: :json
    expect(asset.reload.contact_id).to eq(juan.id)

    patch "#{base}/#{asset.id}", params: { customer_asset: { contact_id: ajeno.id } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(asset.reload.contact_id).to eq(juan.id)

    patch "#{base}/#{asset.id}", params: { customer_asset: { contact_id: '' } }, headers: headers, as: :json
    expect(asset.reload.contact_id).to be_nil
  end

  it 'en un borrado a propósito (fusionar, deshacer…), el equipo de la empresa se queda; el suyo sin organización se borra' do
    company = CustomerAsset.create!(account: account, contact: juan, name: 'Chiller')
    own = CustomerAsset.create!(account: account, contact: ajeno, name: 'Bici')
    expect(juan.destroy).to be(false) # con historia no se borra (ContactDeletionGuard)
    ContactDeletionGuard.bypass do
      juan.destroy!
      ajeno.destroy!
    end
    expect(company.reload.contact_id).to be_nil
    expect(company.organization_id).to eq(organization.id)
    expect(CustomerAsset.exists?(own.id)).to be(false)
  end

  it 'el contacto principal de la organización recibe los avisos de lo que no tiene contacto' do
    pedro = create(:contact, account: account, name: 'Pedro', organization: organization)
    asset = CustomerAsset.create!(account: account, organization: organization, name: 'Chiller')
    organization.update!(primary_contact: pedro)
    expect(asset.notify_contact).to eq(pedro)
    expect(organization.update(primary_contact: ajeno)).to be(false)
  end

  it 'un equipo de la organización sin contacto entra en un mantenimiento de un contacto de ella' do
    asset = CustomerAsset.create!(account: account, organization: organization, name: 'Chiller')
    plan = MaintenancePlan.new(account: account, contact: juan, organization: organization, customer_asset: asset, title: 'Servicio',
                               every: 1, unit: 'month', next_due_on: Date.current, case_type: create_work_order_type)
    plan.valid?
    expect(plan.errors[:customer_asset]).to be_empty
  end

  def create_work_order_type
    CaseType.create!(account: account, name: 'Servicio', case_class: 'work_order')
  rescue ActiveRecord::RecordInvalid
    account.case_types.first
  end
end
