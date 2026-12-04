# frozen_string_literal: true

require 'rails_helper'

# Ajustes › Portales — el Portal del cliente como la «casa» del cliente: sus cotizaciones, el detalle de cada orden,
# abrir solicitudes y la liga al Centro de ayuda (según Ajustes); y las ligas sueltas que regresan a su portal.
RSpec.describe 'Client portal hub' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Acme') }
  let(:ana) { create(:contact, account: account, name: 'Ana Acme', organization_id: organization.id) }
  let(:orden) { CaseType.create!(account: account, name: 'Visita', color: '#0d9488', case_class: :work_order) }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6', case_class: :support, public: true) }
  let(:order) { CaseTicket.create!(account: account, title: 'Revisar minisplit', contact: ana, organization: organization, case_type: orden) }
  let(:quote) do
    Quotes::Builder.new(account, admin).create!({ contact_id: ana.id }).tap { |q| q.update_columns(status: Quote.statuses[:sent]) } # rubocop:disable Rails/SkipsModelValidations
  end
  let(:link) { ClientPortalLink.for!(account: account, organization: organization) }
  let(:base) { "/cliente/#{link.token}" }

  before { account.update!(locale: 'es') }

  def settings(values) = CaseSetting.for_account(account).update!(client_portal: values)

  it 'muestra sus cotizaciones y cada orden con su detalle; lo que se apaga en Ajustes ya no sale' do
    order
    quote
    get base
    expect(response.body).to include(quote.folio, "/servicio/#{order.reload.report_token}")

    settings('quotes' => false)
    get base
    expect(response.body).not_to include(quote.folio)
  end

  it 'el cliente identificado abre una solicitud de un tipo público' do
    soporte
    get base
    expect(response.body).to include('Nueva solicitud')
    post "#{base}/quien", params: { contact_id: ana.id }
    post "#{base}/solicitud", params: { case_type_id: soporte.id, title: 'No imprime la factura', description: 'Desde ayer' }
    ticket = CaseTicket.order(:id).last
    expect(ticket).to have_attributes(title: 'No imprime la factura', contact_id: ana.id, origin: 'web', case_type_id: soporte.id)
    expect(flash[:client_portal_notice]).to include(ticket.folio)

    settings('requests' => false)
    get base
    expect(response.body).not_to include('Nueva solicitud')
  end

  it 'la liga de la orden, la cotización y el reporte regresan a su portal solo si ya se lo compartieron' do
    token = order.ensure_report_token!
    get "/servicio/#{token}"
    expect(response.body).not_to include('/cliente/')
    link
    get "/servicio/#{token}"
    expect(response.body).to include(base)
    get "/cotizacion/#{quote.public_token}"
    expect(response.body).to include(base)
  end
end
