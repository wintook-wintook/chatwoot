# frozen_string_literal: true

require 'rails_helper'

# Ofrecer · «No está en el Catálogo»: el producto del flyer se graba como «No catalogado» (la IA lo dice con su precio
# de promoción y lo cotiza) y «Leer el flyer con IA» propone los datos sin guardar nada.
RSpec.describe 'Motor2 campaigns › Ofrecer lo de un flyer' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:seller) { Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true, settings: {} }, user: admin).save }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'saved', tracking_template: seller, user: admin,
                                       brief: { 'kind' => 'offer', 'offer_what' => 'Promo' }, touches: { 'attempts' => 2 })
  end
  let(:headers) { admin.create_new_auth_token }

  def flyer_file(type = 'image/png')
    file = campaign.files.new(account: account, name: 'flyer', rules: { 'first' => true })
    file.file.attach(io: StringIO.new('img'), filename: 'flyer.png', content_type: type)
    file.save!
    file
  end

  it 'graba lo que no está en el Catálogo como «No catalogado» y la IA lo dice con su promoción' do
    post "/api/v1/accounts/#{account.id}/motor2_campaigns/offer_item",
         params: { name: 'Kit de limpieza', price: '500', description: 'Incluye 3 productos' }, headers: headers, as: :json
    expect(response).to have_http_status(:created)
    item = account.catalog_items.find(response.parsed_body.dig('catalog_item', 'id'))
    expect(item).to have_attributes(name: 'Kit de limpieza', price: 500, description: 'Incluye 3 productos', catalog_status: 'uncatalogued')

    lines = TrackingCampaigns::OfferProducts.lines(account, [{ 'catalog_item_id' => item.id, 'promo_price' => '399' }], nil)
    expect(lines.first).to include('Kit de limpieza', 'precio de promoción $399.00')
    expect(Motor2::CatalogSearch.new(account).item('kit de limpieza')).to eq(item) # la IA lo encuentra para cotizar

    post "/api/v1/accounts/#{account.id}/motor2_campaigns/offer_item", params: { name: 'kit de limpieza' }, headers: headers, as: :json
    expect(response.parsed_body.dig('catalog_item', 'id')).to eq(item.id) # el mismo, no otro
  end

  it 'sin nombre no graba nada' do
    post "/api/v1/accounts/#{account.id}/motor2_campaigns/offer_item", params: { name: ' ' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it '«Leer el flyer con IA» regresa los datos limpios (precios como número, fecha válida)' do
    file = flyer_file
    reader = TrackingCampaigns::FlyerReader.new(campaign)
    allow(TrackingCampaigns::FlyerReader).to receive(:new).and_return(reader)
    allow(reader).to receive_messages(available?: true,
                                      chat: { 'name' => 'Kit de limpieza', 'price' => '$1,200', 'promo_price' => '999.50 MXN',
                                              'valid_until' => '2026-12-31', 'what_is' => 'Incluye 3 productos', 'conditions' => '' })
    post "/api/v1/accounts/#{account.id}/motor2_campaigns/#{campaign.id}/files/#{file.id}/read", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['flyer']).to include('name' => 'Kit de limpieza', 'price' => '1200.0', 'promo_price' => '999.5',
                                                     'valid_until' => '2026-12-31', 'what_is' => 'Incluye 3 productos')
  end

  it 'un PDF no se lee' do
    file = flyer_file('application/pdf')
    post "/api/v1/accounts/#{account.id}/motor2_campaigns/#{campaign.id}/files/#{file.id}/read", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('no es una imagen')
  end
end
