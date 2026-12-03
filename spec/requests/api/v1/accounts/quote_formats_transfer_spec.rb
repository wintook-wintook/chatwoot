# frozen_string_literal: true

require 'rails_helper'

# Cotizaciones › Formatos — exportar el diseño a un .json e importarlo en otra cuenta (Quotes::FormatTransfer).
RSpec.describe 'Quote Formats export / import' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:other)   { create(:account, locale: 'es') }
  let(:other_admin) { create(:user, account: other, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/quote_formats" }
  let(:settings) do
    { 'brand' => { 'color' => '#0f766e', 'font' => 'Lato' },
      'header' => { 'company' => { 'legal_name' => 'GM Transport SA' }, 'quote_fields' => %w[valid_until payment_term] },
      'items' => { 'columns' => %w[sku amount], 'custom_columns' => [{ 'label' => 'Margen', 'formula' => 'importe - costo' }] },
      'terms' => { 'text' => 'Pago a {{condicion_pago}}.' },
      'pages' => { 'header' => 'reduced' } }
  end
  let(:format) do
    account.quote_formats.create!(name: 'GM Transport', settings: settings).tap do |f|
      f.logo.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'logo.png', content_type: 'image/png')
    end
  end

  def export(params = {})
    post "#{url}/#{format.id}/export", params: params, headers: admin.create_new_auth_token, as: :json
    response.body
  end

  def import(text, into: other, user: other_admin)
    file = Rack::Test::UploadedFile.new(StringIO.new(text), 'application/json', original_filename: 'formato.json')
    post "/api/v1/accounts/#{into.id}/quote_formats/import", params: { file: file }, headers: user.create_new_auth_token
    response.parsed_body
  end

  it 'lo exportado en una cuenta sale igual en otra: diseño y logo, sin los datos de la empresa de origen' do
    text = export
    expect(response.headers['Content-Disposition']).to include('formato-gm-transport.json')
    expect(JSON.parse(text)).to include('kind' => 'kontrolya.quote_format', 'version' => 1, 'name' => 'GM Transport',
                                        'settings' => hash_including('header' => hash_excluding('company')))

    copy = other.quote_formats.find(import(text)['imported_id'])
    expect(copy).to have_attributes(name: 'GM Transport', is_default: false)
    expect(copy.config['brand']).to include('color' => '#0f766e', 'font' => 'Lato')
    expect(copy.config.dig('items', 'custom_columns', 0)).to include('label' => 'Margen', 'formula' => 'importe - costo')
    expect(copy.config).to include('terms' => { 'text' => 'Pago a {{condicion_pago}}.' },
                                   'header' => hash_including('quote_fields' => %w[valid_until payment_term], 'company' => {}))
    expect(copy.logo.blob.download).to eq(format.logo.blob.download)
  end

  it 'con datos de la empresa y sin logo; lo de pantalla aunque no esté guardado; el nombre repetido no choca' do
    text = export(logo: false, company: true, name: 'Para clientes', settings: settings.merge('brand' => { 'color' => '#b91c1c' }))
    data = JSON.parse(text)
    expect(data).not_to have_key('logo')
    expect(data['settings']['header']['company']).to include('legal_name' => 'GM Transport SA')

    first = account.quote_formats.find(import(text, into: account, user: admin)['imported_id'])
    second = account.quote_formats.find(import(text, into: account, user: admin)['imported_id'])
    expect(first).to have_attributes(name: 'Para clientes', logo: have_attributes(attached?: false))
    expect(first.config['brand']['color']).to eq('#b91c1c')
    expect(second.name).to eq('Para clientes (importado)')
  end

  it 'archivos que no sirven no crean nada' do
    count = other.quote_formats.count
    expect(import('no es json')['error']).to eq(['El archivo no es un formato de cotización exportado.'])
    expect(import({ kind: 'otra cosa', settings: {} }.to_json)).to have_key('error')

    bad_formula = JSON.parse(export).deep_merge('settings' => { 'items' => { 'custom_columns' => [{ 'label' => 'X', 'formula' => 'precioo * 2' }] } })
    expect(import(bad_formula.to_json)['error'].first).to include('precioo')

    bad_logo = JSON.parse(export).merge('logo' => { 'filename' => 'x.png', 'content_type' => 'image/png', 'data' => 'no-base64!' })
    expect(import(bad_logo.to_json)['error']).to be_present
    expect(other.quote_formats.count).to eq(count)
  end

  it 'solo quien edita formatos exporta e importa' do
    agent = create(:user, account: account, role: :agent)
    seller = AccessRole.for_account(account).find { |role| role.key == 'seller' }
    account.account_users.find_by(user: agent).update!(access_role: seller)
    post "#{url}/#{format.id}/export", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
    import(export, into: account, user: agent)
    expect(response).to have_http_status(:forbidden)
  end
end
