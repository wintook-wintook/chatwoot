# frozen_string_literal: true

require 'rails_helper'

# ¿La IA calla en la conversación por su campaña? Pausada a mano o terminada con la IA apagada.
RSpec.describe TrackingCampaigns::Silence do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'running', user: admin, inbox: inbox,
                                       scheduled_for: 1.day.ago, brief: { 'kind' => 'offer' }, touches: { 'attempts' => 2 })
  end

  def tracking(status, state = {})
    ContactTracking.create!(account: account, contact: contact, inbox: inbox, conversation: conversation, tracking_campaign: campaign,
                            scheduled_for: 1.hour.from_now, status: status, max_attempts: 2, objective: 'Vender', motor2_state: state)
  end

  def pause!(reason = nil) = campaign.update_columns(status: 'paused', paused_reason: reason) # rubocop:disable Rails/SkipsModelValidations

  it 'en curso no calla; pausada a mano sí; pausada por Meta no' do
    tracking('active')
    expect(described_class.conversation?(conversation.id)).to be(false)
    pause!
    expect(TrackingCampaign.silences_conversation?(conversation.id)).to be(true)
    pause!('Plantilla rechazada')
    expect(described_class.conversation?(conversation.id)).to be(false)
  end

  it 'también calla al que ya terminó sus toques y sigue en su seguimiento corto' do
    tracking('completed', { 'follow_up' => true })
    expect(described_class.conversation?(conversation.id)).to be(false)
    pause!
    expect(described_class.conversation?(conversation.id)).to be(true)
  end

  it 'no por un seguimiento corto viejo si después hay otro seguimiento' do
    tracking('completed', { 'follow_up' => true })
    pause!
    ContactTracking.create!(account: account, contact: contact, inbox: inbox, conversation: conversation, scheduled_for: 1.hour.from_now,
                            status: 'completed', max_attempts: 1, objective: 'Otro seguimiento')
    expect(described_class.conversation?(conversation.id)).to be(false)
  end

  describe 'Terminar y que la IA deje de contestar' do
    it 'sin la casilla la plática sigue; con ella, la IA calla' do
      tracking('active')
      TrackingCampaigns::Finish.new(campaign).perform
      expect(described_class.conversation?(conversation.id)).to be(false)

      campaign.update_columns(status: 'running') # rubocop:disable Rails/SkipsModelValidations
      TrackingCampaigns::Finish.new(campaign, stop_ai: true).perform
      expect(campaign.reload).to have_attributes(status: 'finished', ai_off?: true, silenced?: true)
      expect(described_class.conversation?(conversation.id)).to be(true)
    end

    it 'por la API (stop_ai)', type: :request do
      tracking('active')
      post "/api/v1/accounts/#{account.id}/tracking_campaigns/#{campaign.id}/finish",
           params: { stop_ai: true }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
      expect(campaign.reload.brief['ai_off']).to be(true)
    end
  end

  it 'Motor2::ReplyJob no contesta si al llegar su turno la campaña ya está pausada' do
    seller = Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: false, settings: {} }, user: admin).save
    tracking('active').update!(tracking_template: seller)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'Hola')
    reply = instance_double(Motor2::Reply, call: nil)
    allow(Motor2::Reply).to receive(:new).and_return(reply)
    Motor2::ReplyJob.perform_now(message.id)
    expect(Motor2::Reply).to have_received(:new).once

    pause!
    Motor2::ReplyJob.perform_now(message.id)
    expect(Motor2::Reply).to have_received(:new).once
  end
end
