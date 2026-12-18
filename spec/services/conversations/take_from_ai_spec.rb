# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Conversations::TakeFromAi do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, additional_attributes: { 'ai_campaign' => 5 }) }

  it 'pausa el Seguimiento IA, se la asigna a quien la toma y la saca de «En campaña»' do
    follow_up = AiFollowUp.new(account: account, conversation: conversation, objective: 'Que confirme', status: 'active')
    follow_up.save!(validate: false)

    expect(described_class.new(conversation, user).call).to eq(1)
    expect(follow_up.reload.status).to eq('paused')
    expect(conversation.reload.assignee).to eq(user)
    expect(conversation.additional_attributes).not_to have_key('ai_campaign')
  end

  it 'sin agente que pausar, igual se la asigna' do
    expect(described_class.new(conversation, user).call).to eq(0)
    expect(conversation.reload.assignee).to eq(user)
  end
end
