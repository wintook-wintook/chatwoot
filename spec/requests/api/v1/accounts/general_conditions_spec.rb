# frozen_string_literal: true

require 'rails_helper'

# Catálogos › Condiciones generales: el catálogo, la que elige la cotización (con copia de su contenido) y cómo sale
# el bloque Condiciones: las del formato mandan; si no trae, la condición general (con variables) y el texto libre;
# las enviadas antes de esto (terms_legacy) siguen como antes.
RSpec.describe 'General Conditions API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Jane Pérez') }
  let(:url)     { "/api/v1/accounts/#{account.id}/general_conditions" }
  let(:quotes_url) { "/api/v1/accounts/#{account.id}/quotes" }
  let(:headers) { admin.create_new_auth_token }

  def create_quote(extra = {})
    post quotes_url, params: { quote: { contact_id: contact.id }.merge(extra),
                               items: [{ description: 'Servicio', quantity: 1, unit_price: 100 }] },
                     headers: headers, as: :json
    Quote.find(response.parsed_body.dig('quote', 'id'))
  end

  def terms_of(quote, format_settings = {})
    format = account.quote_formats.create!(name: "F#{SecureRandom.hex(3)}", settings: Quotes::FormatSettings.clean(format_settings))
    Quotes::Document.new(quote.reload, format: format).terms
  end

  it 'alta con título y contenido, sin títulos repetidos; trae las variables; la que se usa no se borra' do
    post url, params: { general_condition: { title: 'Garantía', body: "Garantía de 1 año.\r\nPara {{cliente}}." } },
              headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body['variables']).to include('cliente', 'condicion_pago')
    condition = account.general_conditions.first
    expect(condition.body).to eq("Garantía de 1 año.\nPara {{cliente}}.")

    post url, params: { general_condition: { title: ' garantía ', body: 'x' } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    create_quote(general_condition_id: condition.id)
    delete "#{url}/#{condition.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch "#{url}/#{condition.id}", params: { general_condition: { active: false } }, headers: headers, as: :json
    expect(condition.reload.active).to be(false)
  end

  it 'el Vendedor la consulta pero no la cambia' do
    seller = AccessRole.for_account(account).find { |role| role.key == 'seller' }
    account.account_users.find_by(user: agent).update!(access_role: seller)
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['can_edit']).to be(false)
    post url, params: { general_condition: { title: 'Otra', body: 'x' } }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'la cotización guarda la copia: el borrador toma el contenido nuevo, la enviada conserva el suyo; la versión nueva la copia' do
    condition = account.general_conditions.create!(title: 'Garantía', body: 'Un año.')
    draft = create_quote(general_condition_id: condition.id)
    sent = create_quote(general_condition_id: condition.id)
    sent.update!(status: :sent)
    expect(draft.general_condition_text).to eq('Un año.')

    condition.update!(body: 'Dos años.')
    expect(draft.reload.general_condition_text).to eq('Dos años.')
    expect(sent.reload.general_condition_text).to eq('Un año.')

    get "#{quotes_url}/#{sent.id}", headers: headers, as: :json
    expect(response.parsed_body['quote']).to include('general_condition_id' => condition.id, 'general_condition_text' => 'Un año.',
                                                     'terms_legacy' => false)
    post "#{quotes_url}/#{sent.id}/new_version", headers: headers, as: :json
    expect(Quote.find(response.parsed_body.dig('quote', 'id')).general_condition_text).to eq('Dos años.')

    other = create(:account).general_conditions.create!(title: 'Ajena', body: 'x')
    post quotes_url, params: { quote: { contact_id: contact.id, general_condition_id: other.id } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'las condiciones adicionales aceptan hasta 20,000 caracteres' do
    quote = create_quote(terms: 'a' * 20_000)
    expect(quote.terms.length).to eq(20_000)
    patch "#{quotes_url}/#{quote.id}", params: { quote: { terms: 'a' * 20_001 } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(quote.reload.terms.length).to eq(20_000)
  end

  describe 'el bloque Condiciones' do
    let(:condition) { account.general_conditions.create!(title: 'Garantía', body: 'Garantía para {{cliente}}.') }
    let(:quote) { create_quote(general_condition_id: condition.id, terms: 'Entrega en 5 días.') }

    it 'sin condiciones en el formato: la condición general (con variables) y después el texto libre' do
      expect(terms_of(quote)).to eq("Garantía para Jane Pérez.\n\nEntrega en 5 días.")
      quote.update!(general_condition_id: nil)
      expect(terms_of(quote)).to eq('Entrega en 5 días.')
    end

    it 'si el formato trae las suyas, mandan esas (lo de la cotización se conserva)' do
      expect(terms_of(quote, 'terms' => { 'text' => 'Las del formato, {{cliente}}.' })).to eq('Las del formato, Jane Pérez.')
      expect(quote.reload).to have_attributes(terms: 'Entrega en 5 días.', general_condition_id: condition.id)
    end

    it 'las enviadas antes de esto siguen como antes: sus condiciones escritas tapan las del formato' do
      quote.update!(terms_legacy: true, general_condition_id: nil)
      expect(terms_of(quote, 'terms' => { 'text' => 'Las del formato.' })).to eq('Entrega en 5 días.')
      quote.update!(terms: nil)
      expect(terms_of(quote, 'terms' => { 'text' => 'Las del formato.' })).to eq('Las del formato.')
    end
  end
end
