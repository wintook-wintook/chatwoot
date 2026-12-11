# frozen_string_literal: true

require 'rails_helper'

# Borrar un contacto (2026-12-09): con historia del negocio no se borra (ContactDeletionGuard); en los borrados a
# propósito (fusionar, deshacer, demos…) lo suyo pasa a su empresa como desde el 2026-12-07 (ContactOwnedRecords).
RSpec.describe Contact, type: :request do
  let(:account) { create(:account, locale: 'es') }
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

  it 'con historia no se borra y dice lo que tiene; sugiere fusionar' do
    records_of(juan)
    delete "/api/v1/accounts/#{account.id}/contacts/#{juan.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('No se puede borrar', '1 caso', '1 tarea', '1 equipo', '1 cotización',
                                                       'Fusionar contacto')
    expect(described_class.exists?(juan.id)).to be(true)
  end

  it 'también con conversaciones (aunque no tenga nada más)' do
    create(:conversation, account: account, contact: juan, inbox: create(:inbox, account: account))
    I18n.with_locale(:es) { expect(juan.reload.destroy).to be(false) }
    expect(juan.errors.full_messages.join).to include('1 conversación')
  end

  it 'sin historia se borra (con lo que solo tiene sentido con él)' do
    solo = create(:contact, account: account, name: 'Solo')
    solo.contact_organizations.create!(account: account, organization: organization)
    delete "/api/v1/accounts/#{account.id}/contacts/#{solo.id}", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(described_class.exists?(solo.id)).to be(false)
  end

  it 'en un borrado a propósito, lo suyo se queda en la organización y las cotizaciones pasan a su contacto principal' do
    pedro = create(:contact, account: account, name: 'Pedro', organization: organization)
    organization.update!(primary_contact: pedro)
    rec = records_of(juan)
    ContactDeletionGuard.bypass { juan.destroy! }

    expect(rec[:ticket].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:task].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:asset].reload).to have_attributes(contact_id: nil, organization_id: organization.id)
    expect(rec[:quote].reload).to have_attributes(contact_id: pedro.id, organization_id: organization.id)
  end

  it 'fusionar pasa todo al que se queda, también ruta, cobranza y sus organizaciones' do
    rec = records_of(juan)
    other_org = Organization.create!(account: account, name: 'Beta')
    base = create(:contact, account: account, name: 'Juan bueno', organization: other_org)
    visit = RouteVisit.create!(account: account, user: user, contact: juan, visit_on: Date.current) if defined?(RouteVisit)
    customer = account.receivable_customers.create!(external_key: 'k:1', name: 'Hotel Sol', contact: juan, link_status: 'linked')

    ContactMergeAction.new(account: account, base_contact: base, mergee_contact: juan).perform

    expect(described_class.exists?(juan.id)).to be(false)
    expect(rec[:quote].reload.contact_id).to eq(base.id)
    expect(rec[:ticket].reload.contact_id).to eq(base.id)
    expect(customer.reload.contact_id).to eq(base.id)
    expect(visit.reload.contact_id).to eq(base.id) if visit
    expect(base.reload.works_with?(organization.id)).to be(true)
  end
end
