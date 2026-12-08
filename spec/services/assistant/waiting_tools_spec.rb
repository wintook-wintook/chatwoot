# frozen_string_literal: true

require 'rails_helper'

# Dali — «¿quién está esperando respuesta?», «¿qué se escaló hoy?».
RSpec.describe Assistant::WaitingTools do
  let(:account) { create(:account, locale: 'es') }
  let(:boss) { create(:user, account: account, role: :administrator, name: 'Laura Jefa') }
  let(:agent_user) { create(:user, account: account, role: :agent, name: 'Juan Vendedor') }

  def ask(user, args = {})
    grant = account.account_users.find_by(user: user).access_grant
    Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone).call('waiting_conversations', args)[:result]
  end

  def waiting_for(user)
    conversation = create(:conversation, account: account, assignee: user)
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :incoming,
                     sender: conversation.contact, created_at: 20.minutes.ago)
    conversation
  end

  it 'quien dirige ve a todos y lo escalado de hoy' do
    mine = waiting_for(agent_user)
    waiting_for(boss)
    ReportingEvent.create!(name: 'conversation_escalated', value: 2, account_id: account.id, inbox_id: mine.inbox_id,
                           user_id: agent_user.id, conversation_id: mine.id)

    result = ask(boss)
    expect(result[:waiting][:total]).to eq(2)
    expect(result[:escalated]).to contain_exactly(include(id: mine.display_id, level: 2, owner: agent_user.available_name))
  end

  it 'los demás solo ven lo suyo' do
    allow(CaseSetting).to receive(:for_account).and_return(instance_double(CaseSetting, business_summary_visible_to?: false))
    waiting_for(agent_user)
    waiting_for(boss)

    expect(ask(agent_user)[:waiting][:total]).to eq(1)
    expect(ask(agent_user, 'person' => 'Laura')[:available]).to be(false)
  end
end
