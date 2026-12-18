# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'La atiendo yo' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, additional_attributes: { 'ai_campaign' => 5 }) }

  it 'el Administrador toma la conversación de campaña' do
    post "/api/v1/accounts/#{account.id}/ready_agent_sessions/take", params: { conversation_id: conversation.display_id },
                                                                     headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(conversation.reload.assignee).to eq(admin)
  end

  it 'quien no puede tomar las sin asignar, no' do
    viewer = create(:user, account: account, role: :agent)
    create(:inbox_member, user: viewer, inbox: inbox)
    role = AccessRole.for_account(account).find { |r| r.key == 'supervisor' }
    role.update!(actions: role.actions.merge('take_unassigned' => false))
    account.account_users.find_by(user_id: viewer.id).update!(access_role: role)

    post "/api/v1/accounts/#{account.id}/ready_agent_sessions/take", params: { conversation_id: conversation.display_id },
                                                                     headers: viewer.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(conversation.reload.assignee).to be_nil
  end
end
