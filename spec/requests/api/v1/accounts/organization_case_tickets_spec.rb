# frozen_string_literal: true

require 'rails_helper'

# Casos de la organización sin contacto (2026-12-07): se dan de alta desde la organización (también una oportunidad),
# no son internos, se les liga un contacto de ella después y los casos que nacen de ellos siguen en la organización.
RSpec.describe 'Casos de la organización sin contacto' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Hotel Sol') }
  let(:juan) { create(:contact, account: account, name: 'Juan', organization: organization) }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:headers) { admin.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/organizations/#{organization.id}/case_tickets" }

  it 'se da de alta solo con la organización y no es interno' do
    post url, params: { case_ticket: { case_type_id: support.id, title: 'Falla en el chiller' } }, headers: headers, as: :json
    expect(response).to have_http_status(:created), response.body
    ticket = CaseTicket.find(response.parsed_body['case_ticket']['id'])
    expect(ticket).to have_attributes(contact_id: nil, organization_id: organization.id, origin: 'manual')
    expect(ticket.internal?).to be(false)
  end

  it 'sin organización ni contacto (ni solicitante) no se guarda' do
    ticket = CaseTicket.new(account: account, title: 'Nada', case_type: support, origin: :manual)
    expect(ticket.valid?).to be(false)
  end

  it 'se le liga un contacto de la organización y se queda en ella' do
    ticket = CaseTicket.create!(account: account, title: 'Falla', case_type: support, origin: :manual, organization: organization)
    patch "/api/v1/accounts/#{account.id}/case_tickets/#{ticket.id}/assign_client", params: { contact_id: juan.id },
                                                                                    headers: headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(ticket.reload).to have_attributes(contact_id: juan.id, organization_id: organization.id)

    ajeno = create(:contact, account: account, organization: Organization.create!(account: account, name: 'Otra'))
    other = CaseTicket.create!(account: account, title: 'Otra falla', case_type: support, origin: :manual, organization: organization)
    patch "/api/v1/accounts/#{account.id}/case_tickets/#{other.id}/assign_client", params: { contact_id: ajeno.id },
                                                                                   headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'un caso de otro (sin contacto) sigue siendo de la organización' do
    ticket = CaseTicket.create!(account: account, title: 'Falla', case_type: support, origin: :manual, organization: organization)
    child = Cases::OrchestratorService.new(account: account, contact: nil).create_for_manual(title: 'Seguimiento', organization: organization)
    expect(child).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(child.internal?).to be(false)
    expect(ticket.internal?).to be(false)
  end
end
