# frozen_string_literal: true

require 'rails_helper'

# Catálogos › Condiciones de pago: el catálogo, la que toma la cotización (del cliente o la predeterminada), la copia
# del nombre y cómo sale en el documento (encabezado, encabezado reducido y la variable {{condicion_pago}}).
RSpec.describe 'Payment Terms API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Jane Pérez') }
  let(:url)     { "/api/v1/accounts/#{account.id}/payment_terms" }
  let(:quotes_url) { "/api/v1/accounts/#{account.id}/quotes" }
  let(:headers) { admin.create_new_auth_token }

  def create_quote(extra = {})
    post quotes_url, params: { quote: { contact_id: contact.id }.merge(extra),
                               items: [{ description: 'Servicio', quantity: 1, unit_price: 100 }] },
                     headers: headers, as: :json
    Quote.find(response.parsed_body.dig('quote', 'id'))
  end

  it 'agrega las comunes, una nueva, marca la predeterminada (solo una) y no repite nombres' do
    get url, headers: headers, as: :json
    expect(response.parsed_body['presets']).to include('Contado', 'Crédito 30 días')
    expect(response.parsed_body['can_edit']).to be(true)

    post "#{url}/presets", params: { names: ['Contado', 'Crédito 30 días', 'Inventada'] }, headers: headers, as: :json
    expect(response.parsed_body['payment_terms'].pluck('name')).to eq(['Contado', 'Crédito 30 días'])
    expect(response.parsed_body['presets']).not_to include('Contado')

    post url, params: { payment_term: { name: ' crédito 30 DÍAS ' } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    contado, credito = account.payment_terms.ordered.to_a
    patch "#{url}/#{contado.id}", params: { payment_term: { is_default: true } }, headers: headers, as: :json
    patch "#{url}/#{credito.id}", params: { payment_term: { is_default: true } }, headers: headers, as: :json
    expect(account.payment_terms.where(is_default: true).pluck(:name)).to eq(['Crédito 30 días'])

    patch "#{url}/#{credito.id}", params: { payment_term: { active: false } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'el Vendedor la consulta pero no la cambia; la que se usa no se borra' do
    seller = AccessRole.for_account(account).find { |role| role.key == 'seller' }
    account.account_users.find_by(user: agent).update!(access_role: seller)
    term = account.payment_terms.create!(name: 'Contado')
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['can_edit']).to be(false)
    post url, params: { payment_term: { name: 'Otra' } }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    create_quote(payment_term_id: term.id)
    delete "#{url}/#{term.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(term.reload).to be_present

    unused = account.payment_terms.create!(name: 'Sin usar')
    delete "#{url}/#{unused.id}", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(PaymentTerm.exists?(unused.id)).to be(false)
  end

  it 'la cotización nueva toma la del cliente o la predeterminada; guarda la copia del nombre' do
    default = account.payment_terms.create!(name: 'Contado', is_default: true)
    credit = account.payment_terms.create!(name: 'Crédito 30 días')

    expect(create_quote).to have_attributes(payment_term_id: default.id, payment_term_name: 'Contado')

    organization = account.organizations.create!(name: 'ACME', payment_term: credit)
    contact.update!(organization: organization)
    get "#{quotes_url}/withholdings_default", params: { contact_id: contact.id }, headers: headers
    expect(response.parsed_body['payment_term_id']).to eq(credit.id)

    quote = create_quote
    expect(quote).to have_attributes(payment_term_id: credit.id, payment_term_name: 'Crédito 30 días')
    expect(create_quote(payment_term_id: '')).to have_attributes(payment_term_id: nil, payment_term_name: nil)
  end

  it 'al renombrarla el borrador toma el nombre nuevo, la enviada conserva el que vio el cliente; la versión nueva la copia' do
    credit = account.payment_terms.create!(name: 'Crédito 30 días', is_default: true)
    quote = create_quote
    # Renombrar: el borrador toma el nombre nuevo; la enviada conserva el que vio el cliente.
    sent = create_quote
    sent.update!(status: :sent)
    credit.update!(name: 'Crédito 30 días naturales')
    expect(quote.reload.payment_term_name).to eq('Crédito 30 días naturales')
    expect(sent.reload.payment_term_name).to eq('Crédito 30 días')

    get "#{quotes_url}/#{sent.id}", headers: headers, as: :json
    expect(response.parsed_body['quote']).to include('payment_term_id' => credit.id, 'payment_term_name' => 'Crédito 30 días')

    post "#{quotes_url}/#{sent.id}/new_version", headers: headers, as: :json
    copy = Quote.find(response.parsed_body.dig('quote', 'id'))
    expect(copy).to have_attributes(payment_term_id: credit.id, payment_term_name: 'Crédito 30 días naturales')
  end

  it 'una desactivada del cliente ya no se toma; otra cuenta no se puede usar' do
    default = account.payment_terms.create!(name: 'Contado', is_default: true)
    old = account.payment_terms.create!(name: 'Crédito 90 días', active: false)
    contact.update!(organization: account.organizations.create!(name: 'ACME', payment_term: old))
    expect(create_quote.payment_term_id).to eq(default.id)

    other = create(:account).payment_terms.create!(name: 'Ajena')
    post quotes_url, params: { quote: { contact_id: contact.id, payment_term_id: other.id } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'el cliente guarda la suya desde Clientes' do
    term = account.payment_terms.create!(name: 'Crédito 15 días')
    organization = account.organizations.create!(name: 'ACME')
    patch "/api/v1/accounts/#{account.id}/organizations/#{organization.id}",
          params: { organization: { payment_term_id: term.id } }, headers: headers, as: :json
    expect(response.parsed_body.dig('organization', 'payment_term_id')).to eq(term.id)
    expect(organization.reload.payment_term).to eq(term)
  end

  describe 'en el documento' do
    let(:quote) do
      account.payment_terms.create!(name: 'Crédito 30 días', is_default: true)
      create_quote
    end

    def html(settings)
      format = account.quote_formats.create!(name: 'F', settings: Quotes::FormatSettings.clean(settings))
      doc = Quotes::Document.new(quote, format: format)
      I18n.with_locale(:es) { ApplicationController.render(partial: 'quotes/document', locals: { doc: doc }) }
    end

    it 'sale en el encabezado solo si el formato la pide, y como variable' do
      expect(html({})).not_to include('Condición de pago')
      expect(html({})).to include('Vigente hasta')

      shown = html('header' => { 'quote_fields' => %w[payment_term] },
                   'terms' => { 'text' => 'Forma de pago: {{condicion_pago}}' })
      expect(shown).to include('Condición de pago: Crédito 30 días')
      expect(shown).to include('Forma de pago: Crédito 30 días')
      expect(shown).not_to include('Vigente hasta')
    end

    it 'en el encabezado reducido de las hojas siguientes' do
      format = account.quote_formats.create!(name: 'F', settings: Quotes::FormatSettings.clean(
        'pages' => { 'header' => 'reduced', 'reduced_fields' => %w[folio date payment_term] }
      ))
      doc = Quotes::Document.new(quote, format: format, paged: true)
      region = ApplicationController.render(template: 'quotes/page_region', layout: false, locals: { doc: doc, region: :header })
      expect(region).to include("#{quote.folio}</strong> · #{Time.zone.today.strftime('%d/%m/%Y')} · Crédito 30 días")
    end
  end
end
