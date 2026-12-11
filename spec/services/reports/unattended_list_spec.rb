# frozen_string_literal: true

require 'rails_helper'

# «Sin atender ahora»: abiertas donde el cliente espera respuesta, por cuánto lleva esperando.
RSpec.describe Reports::UnattendedList do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other) { create(:user, account: account, role: :agent) }

  def conversation_with(*steps, assignee: agent)
    conversation = create(:conversation, account: account, assignee: assignee)
    steps.each do |type, ago|
      create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: type,
                       sender: type == :incoming ? conversation.contact : agent, created_at: ago.ago)
    end
    conversation
  end

  def group(result, key) = result[:groups].find { |g| g[:key] == key }

  it 'agrupa por cuánto lleva esperando y marca las que nunca tuvieron respuesta' do
    old = conversation_with([:incoming, 2.days])
    hour = conversation_with([:incoming, 3.hours], [:outgoing, 2.hours], [:incoming, 90.minutes])
    five = conversation_with([:incoming, 10.minutes])
    fresh = conversation_with([:incoming, 1.minute])
    conversation_with([:incoming, 1.hour], [:outgoing, 30.minutes]) # atendida

    result = described_class.new(account).call

    expect(result).to include(total: 4, never: 3)
    expect(group(result, 'day')[:items].pluck(:id)).to eq([old.display_id])
    expect(group(result, 'hour')[:items]).to contain_exactly(include(id: hour.display_id, never: false))
    expect(group(result, 'five')[:items].pluck(:id)).to eq([five.display_id])
    expect(group(result, 'new')[:items].pluck(:id)).to eq([fresh.display_id])
  end

  it 'de una persona: solo las suyas' do
    mine = conversation_with([:incoming, 10.minutes])
    conversation_with([:incoming, 10.minutes], assignee: other)

    result = described_class.new(account, assignee_id: agent.id).call

    expect(result[:total]).to eq(1)
    expect(group(result, 'five')[:items].pluck(:id)).to eq([mine.display_id])
  end
end
