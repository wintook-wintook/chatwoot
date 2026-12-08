# frozen_string_literal: true

require 'rails_helper'

# Al borrar un contacto, todo lo suyo pasa a su empresa (2026-12-07).
RSpec.describe Contact, type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:organization) { Organization.create!(account: account, name: 'Hotel Sol') }
  let!(:juan) { create(:contact, account: account, name: 'Juan', organization: organization) }
  let(:type) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:headers) { create(:user, account: account, role: :administrator).create_new_auth_token }

  def records_of(contact)
    { ticket: CaseTicket.create!(account: account, title: 'Falla', case_type: type, origin: :manual, contact: contact),
      task: CaseTask.create!(account: account, title: 'Llamar', contact: contact, assignee: user, requester: user),
      asset: CustomerAsset.create!(account: account, contact: contact, name: 'Chiller'),
      quote: account.quotes.create!(contact: contact) }
  end

  it 'lo suyo se queda en la organización y las cotizaciones pasan a su contacto principal' do
    pedro = create(:contact, account: account, name: 'Pedro', organization: organization)
    organization.update!(primary_contact: pedro)
    rec = records_of(juan)
    juan.destroy!

    expect(rec[:ticket].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:task].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:asset].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:quote].reload).to have_attributes(contact_id: pedro.id, organization_id: organization.id)
  end

  it 'si es el único contacto y tiene cotizaciones, no se borra y lo dice' do
    records_of(juan)
    delete "/api/v1/accounts/#{account.id}/contacts/#{juan.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Hotel Sol')
    expect(described_class.exists?(juan.id)).to be(true)
  end

  it 'sin organización se borra lo suyo como siempre (el caso se queda sin contacto)' do
    solo = create(:contact, account: account, name: 'Solo')
    rec = records_of(solo)
    solo.destroy!
    expect(CustomerAsset.exists?(rec[:asset].id)).to be(false)
    expect(Quote.exists?(rec[:quote].id)).to be(false)
    expect(CaseTask.exists?(rec[:task].id)).to be(false)
    expect(rec[:ticket].reload.contact_id).to be_nil
  end
end
