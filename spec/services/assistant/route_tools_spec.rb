# frozen_string_literal: true

require 'rails_helper'

# Dali — Venta en ruta: «pedido para López: 10 cajas de agua» (tarjeta y al confirmar, el pedido) y «no compró».
RSpec.describe Assistant::RouteTools do
  let(:account) { create(:account, locale: 'es') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:client) { create(:contact, account: account, name: 'Abarrotes López') }
  let(:grant) { account.account_users.find_by(user: user).access_grant }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone) }

  before { account.catalog_items.create!(name: 'Caja de agua', kind: :product, price: 100, active: true) }

  it 'propone el pedido con productos del catálogo y al confirmar lo levanta' do
    result = tools.call('propose_route_order', { 'contact_id' => client.id,
                                                 'items' => [{ 'description' => 'Caja de agua', 'quantity' => 10 }] })
    proposal = result[:proposal]
    expect(proposal['type']).to eq('route_order')
    executor = Assistant::Executor.new(account: account, user: user, grant: grant, zone: Time.zone)
    done = executor.call('route_order', proposal['payload'])
    expect(done['label']).to include('Pedido')
    expect(Quote.orders.where(account_id: account.id).sole).to have_attributes(contact_id: client.id, order_status: 'to_fulfill')
    expect(account.route_visits.sole.status).to eq('ordered')
  end

  it 'rechaza productos que no están en el catálogo y registra «no compró»' do
    result = tools.call('propose_route_order', { 'contact_id' => client.id, 'items' => [{ 'description' => 'Tornillos', 'quantity' => 1 }] })
    expect(result[:result].to_s).to include('Tornillos')
    no_sale = tools.call('propose_no_sale', { 'contact_id' => client.id, 'reason' => 'has_stock' })[:proposal]
    Assistant::Executor.new(account: account, user: user, grant: grant, zone: Time.zone).call('no_sale', no_sale['payload'])
    expect(account.route_visits.sole).to have_attributes(status: 'no_sale', no_sale_reason: 'has_stock')
  end
end
