# frozen_string_literal: true

require 'rails_helper'

# 2026-12-03: al dar de alta un usuario ya se elige su rol de Kontrolya (antes solo «Administrador» o «Agente» y
# había que editarlo después para ver los demás roles).
RSpec.describe 'Alta de usuario con su rol' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:list) { account.crm_lookups.create!(kind: :price_list, name: 'Precio distribuidor', for_distributors: true) }

  it 'queda con el rol elegido (y el distribuidor con su lista de precios)' do
    post "/api/v1/accounts/#{account.id}/agents",
         params: { agent: { name: 'Distribuidor Norte', email: 'norte@example.com', role: 'agent',
                            access_role_key: 'distributor', price_list_id: list.id } },
         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    account_user = account.account_users.joins(:user).find_by(users: { email: 'norte@example.com' })
    expect(account_user.access_role.key).to eq('distributor')
    expect(account_user.price_list_id).to eq(list.id)

    post "/api/v1/accounts/#{account.id}/agents",
         params: { agent: { name: 'Vendedora', email: 'vende@example.com', role: 'agent', access_role_key: 'seller' } },
         headers: admin.create_new_auth_token, as: :json
    expect(account.account_users.joins(:user).find_by(users: { email: 'vende@example.com' }).access_role.key).to eq('seller')
  end
end
