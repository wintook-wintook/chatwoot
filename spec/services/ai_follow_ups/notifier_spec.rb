# frozen_string_literal: true

require 'rails_helper'

# 2026-12-09: al pedir una persona, el Seguimiento IA marca la entrega (handoff_at): el escalamiento de la bandeja y los
# informes de atención la ven esperando a una persona.
RSpec.describe AiFollowUps::Notifier do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account, inbox: create(:inbox, account: account)) }
  let(:follow_up) do
    AiFollowUp.create!(account: account, conversation: conversation, contact: conversation.contact, objective: 'Saber cómo va',
                       created_by: user)
  end

  it 'pide una persona: queda esperando a una persona y asignada a quien delegó' do
    follow_up.update!(status: 'handed_off')
    described_class.new(follow_up).finished

    conversation.reload
    expect(conversation.additional_attributes['handoff_at']).to be_present
    expect(conversation.assignee).to eq(user)
    expect(Conversation.unattended).to include(conversation)
  end

  it 'si cumplió el objetivo no marca entrega' do
    follow_up.update!(status: 'done')
    described_class.new(follow_up).finished
    expect(conversation.reload.additional_attributes.to_h['handoff_at']).to be_nil
  end
end
