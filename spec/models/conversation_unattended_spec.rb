# frozen_string_literal: true

require 'rails_helper'

# Desatendida = el cliente escribió y nadie le contestó después (Reports::AttentionRules::AWAITING_REPLY_SQL).
RSpec.describe Conversation, '.unattended' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }

  def say(type, at, **extra)
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: type,
                     sender: type == :incoming ? conversation.contact : agent, created_at: at, **extra)
  end

  def unattended?
    described_class.unattended.exists?(conversation.id)
  end

  it 'el cliente escribió y nadie le contesta: desatendida' do
    say(:incoming, 10.minutes.ago)
    expect(unattended?).to be(true)
  end

  it 'le contestaron (persona o IA) después de su último mensaje: atendida, aunque antes hubo una automatización' do
    say(:outgoing, 30.minutes.ago, content_attributes: { automation_rule_id: 1 })
    say(:incoming, 20.minutes.ago)
    say(:outgoing, 10.minutes.ago, content_attributes: { ai_agent: { name: 'Ana' } })
    expect(unattended?).to be(false)
  end

  it 'vuelve a escribir después de la respuesta: desatendida otra vez' do
    say(:incoming, 30.minutes.ago)
    say(:outgoing, 20.minutes.ago)
    say(:incoming, 5.minutes.ago)
    expect(unattended?).to be(true)
  end

  it 'una nota privada, una automatización o una campaña no la atienden' do
    say(:incoming, 30.minutes.ago)
    say(:outgoing, 20.minutes.ago, private: true)
    say(:outgoing, 15.minutes.ago, content_attributes: { automation_rule_id: 1 })
    say(:outgoing, 10.minutes.ago, additional_attributes: { campaign_id: 3 })
    expect(unattended?).to be(true)
  end

  it 'la empezamos nosotros y el cliente no ha escrito: no está desatendida' do
    say(:outgoing, 10.minutes.ago, additional_attributes: { campaign_id: 3 })
    expect(unattended?).to be(false)
  end

  describe 'la IA la entregó a una persona' do
    def hand_off(at)
      conversation.update!(additional_attributes: conversation.additional_attributes.merge('handoff_at' => at.utc.iso8601))
    end

    it '«te paso con un asesor» no la atiende: espera a una persona desde la entrega' do
      say(:incoming, 20.minutes.ago)
      say(:outgoing, 15.minutes.ago, content_attributes: { ai_agent: { name: 'Ana' } })
      hand_off(15.minutes.ago)

      expect(unattended?).to be(true)
      waiting = described_class.where(id: conversation.id)
                               .pick(Arel.sql(Reports::AttentionRules::WAITING_FROM_SQL))
      expect(waiting).to be_within(2.seconds).of(15.minutes.ago)
    end

    it 'en cuanto contesta una persona queda atendida' do
      say(:incoming, 20.minutes.ago)
      hand_off(15.minutes.ago)
      say(:outgoing, 5.minutes.ago)

      expect(unattended?).to be(false)
    end
  end
end
