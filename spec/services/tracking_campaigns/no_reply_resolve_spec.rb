# frozen_string_literal: true

require 'rails_helper'

RSpec.describe TrackingCampaigns::NoReplyResolve do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Clima', engine: '2', status: 'running', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       touches: { 'attempts' => 2, 'resolve_days' => days })
  end
  let(:days) { 3 }

  def conversation(age_days, replied: false, assignee: nil)
    conv = create(:conversation, account: account, inbox: inbox, assignee: assignee, additional_attributes: { 'ai_campaign' => campaign.id })
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing, content: 'Hola, te escribimos…')
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :incoming, content: 'Ok') if replied
    conv.update_columns(last_activity_at: age_days.days.ago) # rubocop:disable Rails/SkipsModelValidations
    conv
  end

  it 'resuelve las que nunca contestaron a los días de la campaña; las demás no' do
    old = conversation(4)
    recent = conversation(2)
    replied = conversation(5, replied: true)
    taken = conversation(5, assignee: admin)

    expect(described_class.call).to eq(1)
    expect(old.reload).to be_resolved
    expect([recent, replied, taken].map { |c| c.reload.status }).to all(eq('open'))
  end

  context 'with 0 días' do
    let(:days) { 0 }

    it 'no resuelve ninguna' do
      conversation(20)

      expect(described_class.call).to eq(0)
    end
  end

  it 'una campaña de antes (sin el ajuste) usa 3 días; se guarda 3 por omisión' do
    campaign.update!(touches: { 'attempts' => 2 })
    old = conversation(4)

    described_class.call
    expect(old.reload).to be_resolved
    expect(TrackingCampaigns::Motor2Brief.touches({})['resolve_days']).to eq(3)
  end
end
