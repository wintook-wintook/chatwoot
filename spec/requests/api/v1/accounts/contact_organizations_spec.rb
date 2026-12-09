# frozen_string_literal: true

require 'rails_helper'

# Un contacto en varias organizaciones (2026-12-09): su principal y «También trabaja con», con su papel.
RSpec.describe 'Contacto en varias organizaciones' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:acme) { Organization.create!(account: account, name: 'Acme') }
  let(:beta) { Organization.create!(account: account, name: 'Beta') }
  let(:contact) { create(:contact, account: account, name: 'Laura Contadora', organization: acme) }
  let(:url) { "/api/v1/accounts/#{account.id}/contacts/#{contact.id}/organization_links" }
  let(:headers) { admin.create_new_auth_token }

  def link!(org = beta, role = 'contadora') = contact.contact_organizations.create!(account: account, organization: org, role: role)

  it 'agrega, cambia el papel y quita una organización con la que también trabaja' do
    post url, params: { organization_id: beta.id, role: ' contadora ' }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    row = response.parsed_body['related_organizations'].first
    expect(row).to include('organization_id' => beta.id, 'name' => 'Beta', 'role' => 'contadora')

    patch "#{url}/#{row['id']}", params: { role: 'compras' }, headers: headers, as: :json
    expect(response.parsed_body['related_organizations'].first['role']).to eq('compras')

    delete "#{url}/#{row['id']}", headers: headers, as: :json
    expect(response.parsed_body['related_organizations']).to eq([])
    expect(contact.reload.organization_id).to eq(acme.id)
  end

  it 'no repite una organización ni agrega la principal' do
    link!
    post url, params: { organization_id: beta.id }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post url, params: { organization_id: acme.id }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'el contacto y la organización saben de la relación; si pasa a ser su principal, sale de «También trabaja con»' do
    link!
    get "/api/v1/accounts/#{account.id}/contacts/#{contact.id}", headers: headers, as: :json
    payload = response.parsed_body['payload']
    expect(payload['organization_ids']).to eq([acme.id, beta.id])
    expect(payload['related_organizations'].first).to include('name' => 'Beta', 'role' => 'contadora')

    get "/api/v1/accounts/#{account.id}/organizations/#{beta.id}", headers: headers, as: :json
    expect(response.parsed_body.dig('organization', 'contacts')).to include(include('id' => contact.id, 'related' => true, 'role' => 'contadora'))

    contact.update!(organization: beta)
    expect(contact.reload.contact_organizations).to be_empty
    expect(contact.works_with?(beta.id)).to be(true)
    expect(contact.works_with?(acme.id)).to be(false)
  end

  it 'un caso se puede ligar a una organización con la que también trabaja; a otra no' do
    link!
    type = CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6')
    ticket = CaseTicket.create!(account: account, title: 'Revisar', requester: admin, origin: :internal, case_type: type)
    assign = "/api/v1/accounts/#{account.id}/case_tickets/#{ticket.id}/assign_client"

    patch assign, params: { contact_id: contact.id, organization_id: beta.id }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(ticket.reload).to have_attributes(contact_id: contact.id, organization_id: beta.id)

    other = Organization.create!(account: account, name: 'Gama')
    ticket.update!(origin: :internal, contact: nil, organization: nil)
    patch assign, params: { contact_id: contact.id, organization_id: other.id }, headers: headers, as: :json
    expect(response.parsed_body['error']).to include('otra organización')
  end

  it 'el agente y Dali lo saben' do
    link!
    expect(Motor2::CustomerContext.lines(contact).join).to include('TAMBIÉN TRABAJA CON: Beta (contadora)', 'pregúntale una vez')
    expect(contact.also_works_with_line).to eq('también trabaja con: Beta (contadora)')
  end
end
