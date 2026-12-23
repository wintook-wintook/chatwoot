require 'rails_helper'

RSpec.describe Support::LastMessage do
  let(:account) { create(:account) }
  let(:inbox) { create(:channel_api, account: account).inbox }

  before { stub_const("#{described_class}::RECENT_CONVERSATIONS", 1) }

  def message_at(type, time)
    conversation = create(:conversation, account: account, inbox: inbox)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, created_at: time)
    conversation.update_columns(last_activity_at: time) # rubocop:disable Rails/SkipsModelValidations
  end

  it 'sin conversaciones: nil' do
    expect(described_class.new(inbox).at(:incoming)).to be_nil
  end

  it 'si las recientes no tienen mensajes del cliente, busca en toda la bandeja' do
    message_at(:incoming, 5.days.ago)
    message_at(:outgoing, 1.hour.ago)
    last = described_class.new(inbox)
    expect(last.at(:incoming)).to be_within(1.second).of(5.days.ago)
    expect(last.at(:outgoing)).to be_within(1.second).of(1.hour.ago)
  end

  it 'si toda la bandeja se tarda, :unknown (no «nunca»)' do
    message_at(:outgoing, 1.hour.ago)
    last = described_class.new(inbox)
    allow(Message).to receive(:transaction).and_raise(ActiveRecord::QueryCanceled)
    expect(last.at(:incoming)).to eq(:unknown)
  end
end
