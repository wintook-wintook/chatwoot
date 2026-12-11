# frozen_string_literal: true

require 'rails_helper'

# Contratos de la organización sin contacto (2026-12-07): se dan de alta desde la organización, salen en ella (no en un
# contacto), se les cambia el contacto (solo por uno de ella) y la renovación no truena sin contacto.
RSpec.describe 'Contratos por organización' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Hotel Sol') }
  let!(:juan) { create(:contact, account: account, name: 'Juan', organization: organization) }
  let(:ajeno) { create(:contact, account: account, name: 'Ajeno') }
  let!(:iguala) { account.contract_types.create!(name: 'Póliza', default_every: 1, default_unit: :month) }
  let(:base) { "/api/v1/accounts/#{account.id}/contracts" }
  let(:headers) { admin.create_new_auth_token }

  def org_contract(attrs = {})
    Contract.create!({ account: account, organization: organization, contract_type: iguala, title: 'Póliza chiller', price: 1000,
                       starts_on: Date.current }.merge(attrs))
  end

  it 'se da de alta sin contacto y sale en la organización y en la lista, no en el contacto' do
    attrs = { organization_id: organization.id, contract_type_id: iguala.id, title: 'Póliza chiller', starts_on: Date.current }
    post base, params: { contract: attrs }, headers: headers, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(Contract.last.contact_id).to be_nil

    get base, params: { organization_id: organization.id }, headers: headers
    row = response.parsed_body['contracts'].first
    expect(row['links']['organization']['name']).to eq('Hotel Sol')
    get base, params: { contact_id: juan.id }, headers: headers
    expect(response.parsed_body['contracts']).to be_empty
    get base, params: { q: 'Hotel' }, headers: headers
    expect(response.parsed_body['contracts'].size).to eq(1)
  end

  it 'se le pone o quita el contacto, solo uno de la organización' do
    contract = org_contract
    patch "#{base}/#{contract.id}", params: { contract: { contact_id: juan.id } }, headers: headers, as: :json
    expect(contract.reload.contact_id).to eq(juan.id)
    patch "#{base}/#{contract.id}", params: { contract: { contact_id: ajeno.id } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{base}/#{contract.id}", params: { contract: { contact_id: nil } }, headers: headers, as: :json
    expect(contract.reload.contact_id).to be_nil
  end

  it 'la bolsa de un caso sin contacto no junta los contratos de otros clientes' do
    org_contract
    other = Organization.create!(account: account, name: 'Otra')
    expect(Contracts::Included.of_customer(account.contracts, nil, other.id)).to be_empty
    expect(Contracts::Included.of_customer(account.contracts, nil, nil)).to be_empty
    expect(Contracts::Included.of_customer(account.contracts, nil, organization.id).count).to eq(1)
  end

  it 'el título de la renovación y el aviso usan la organización y su contacto principal' do
    admin
    contract = org_contract
    expect(contract.client_name).to eq('Hotel Sol')
    expect(contract.notify_contact).to eq(juan)
    expect(Contracts::Renewals.responsible(contract)).to eq(admin)
  end
end
