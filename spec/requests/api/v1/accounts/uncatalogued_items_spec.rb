# frozen_string_literal: true

require 'rails_helper'

# Cotización › «Nuevo no catalogado»: se graba en el catálogo como no catalogado (lo puede hacer quien cotiza),
# se encuentra en la búsqueda y en la pestaña «No catalogados»; su precio se puede cambiar en la cotización.
RSpec.describe 'No catalogados' do
  let(:account) { create(:account) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}" }

  before do
    account.account_users.find_by(user: seller).update!(access_role: AccessRole.for_account(account).find { |r| r.key == 'seller' })
  end

  it 'el vendedor lo crea, se busca y su precio queda libre en la cotización' do
    post "#{base}/uncatalogued_items", params: { description: 'Pieza especial' }, headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    item = CatalogItem.find(response.parsed_body.dig('catalog_item', 'id'))
    expect(item).to have_attributes(name: 'Pieza especial', catalog_status: 'uncatalogued')

    get "#{base}/catalog_items", params: { q: 'Pieza', catalog_status: 'uncatalogued' }, headers: seller.create_new_auth_token
    expect(response.parsed_body['catalog_items'].pluck('id')).to eq([item.id])
    get "#{base}/catalog_items", params: { q: 'Pieza', catalog_status: 'catalogued' }, headers: seller.create_new_auth_token
    expect(response.parsed_body['catalog_items']).to be_empty

    contact = create(:contact, account: account)
    contact.update!(owner_id: seller.id)
    post "#{base}/quotes", params: { quote: { contact_id: contact.id },
                                     items: [{ catalog_item_id: item.id, description: 'Pieza especial', quantity: 1, unit_price: 250 }] },
                           headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
  end
end
