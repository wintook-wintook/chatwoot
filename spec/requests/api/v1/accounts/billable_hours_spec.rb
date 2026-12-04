# frozen_string_literal: true

require 'rails_helper'

# Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3): reporte, cotización, tarifa y el tiempo con su cobro.
RSpec.describe 'Billable hours API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:work_type) { CaseType.create!(account: account, name: 'Orden', color: '#0d9488', case_class: :work_order) }
  let(:order) { CaseTicket.create!(account: account, contact: contact, case_type: work_type, title: 'Instalar red', origin: :manual) }
  let(:item) { account.catalog_items.create!(name: 'Hora de consultoría', price: 700, kind: :service) }
  let(:url) { "/api/v1/accounts/#{account.id}/billable_hours" }
  let(:report_url) { "/api/v1/accounts/#{account.id}/case_tickets/#{order.id}/service_report/time_entries" }

  before { account.enable_features!('case_work_order') }

  it 'captura el tiempo con su cobro, lo cambia y sale en Horas por cobrar hasta la cotización' do
    post report_url, params: { minutes: 120, billing: 'billable' }, headers: admin.create_new_auth_token, as: :json
    entry = order.time_entries.last
    expect(entry.billing).to eq('billable')

    patch "#{report_url}/#{entry.id}", params: { billing: 'internal' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('service_report', 'time_entries', 0, 'billing')).to eq('internal')
    entry.reload.update!(billing: 'billable')

    patch "#{url}/settings", params: { billable_item_id: item.id }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('item', 'id')).to eq(item.id)

    get url, params: { month: entry.started_at.strftime('%Y-%m') }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['rows'].sole).to include('hours' => 2.0, 'amount' => 1400.0)
    expect(response.parsed_body['totals']).to eq('hours' => 2.0, 'amount' => 1400.0)

    post "#{url}/quote", params: { month: entry.started_at.strftime('%Y-%m'), contact_id: contact.id },
                         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    expect(Quote.find(response.parsed_body['quote_id']).total).to be_positive
  end

  it 'la tarifa solo la cambia el Administrador' do
    patch "#{url}/settings", params: { billable_item_id: item.id }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'la sugerencia del reporte solo pregunta el cobro si al cliente se le cobra por hora; el menú sale hasta entonces' do
    suggestion = "/api/v1/accounts/#{account.id}/task_reports/suggestion"
    get suggestion, params: { item_type: 'activity', contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('billable' => false)
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['capabilities']).not_to include('hourly_billing')

    organization = account.organizations.create!(name: 'Grupo Norte', kind: 'company', hourly_rate: 700)
    contact.update!(organization_id: organization.id)
    get suggestion, params: { item_type: 'activity', contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('billable' => true, 'billing' => 'billable')
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['capabilities']).to include('hourly_billing')
  end
end
