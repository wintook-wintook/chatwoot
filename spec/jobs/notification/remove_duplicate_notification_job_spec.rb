require 'rails_helper'

RSpec.describe Notification::RemoveDuplicateNotificationJob do
  let(:user) { create(:user) }
  let(:conversation) { create(:conversation) }

  it 'enqueues the job' do
    duplicate_notification = create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    expect do
      described_class.perform_later(duplicate_notification)
    end.to have_enqueued_job(described_class)
      .on_queue('default')
  end

  it 'removes duplicate notifications' do
    create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    duplicate_notification = create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)

    described_class.perform_now(duplicate_notification)
    expect(Notification.count).to eq(1)
  end

  it 'no borra el aviso de otra cosa que tiene el mismo número' do
    ticket = CaseTicket.create!(id: conversation.id, account: conversation.account, title: 'Caso', contact: conversation.contact)
    first = create(:notification, user: user, notification_type: 'conversation_creation', primary_actor: conversation)
    other = create(:notification, user: user, notification_type: 'case_ticket_assignment', primary_actor: ticket)

    described_class.perform_now(other)
    expect(Notification.where(user: user)).to contain_exactly(first, other)
  end
end
