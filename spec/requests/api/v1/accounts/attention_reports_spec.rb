# frozen_string_literal: true

require 'rails_helper'

# Informes › Por usuario (2026-12-07): la tabla de cómo atiende cada persona, para quien ve Informes.
RSpec.describe 'Informe de atención por usuario' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Laura') }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/attention_report" }

  before do
    seller_role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: seller_role)
  end

  it 'el administrador ve la tabla; quien no tiene Informes, no', :aggregate_failures do
    create(:conversation, account: account, assignee: admin, last_activity_at: 1.day.ago)
    ReportingEvent.create!(account: account, name: 'first_response', value: 90, user_id: admin.id, created_at: 1.day.ago)

    get url, params: { since: 7.days.ago.to_i, until: Time.current.to_i }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['people'].first).to include('user_id' => admin.id, 'handled' => 1, 'first_response' => 90.0)
    expect(response.parsed_body).to include('ai', 'team')

    get url, headers: seller.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end
end
