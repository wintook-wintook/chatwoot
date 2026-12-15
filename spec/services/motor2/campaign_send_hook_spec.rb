# frozen_string_literal: true

require 'rails_helper'

# Un seguimiento de campaña que no pasa sus validaciones queda como fallido, con su causa (antes se quedaba «Por salir»).
RSpec.describe Motor2::CampaignSendHook do
  let(:account) { create(:account) }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Prueba', engine: '2', status: 'running', user: create(:user, account: account),
                                       scheduled_for: Time.current, brief: { 'kind' => 'communicate' })
  end
  let(:tracking) { create(:contact_tracking, account: account, tracking_campaign: campaign) }
  let(:job) { ContactTrackingJob.new }

  def stuck!(attrs = {}) = tracking.update_columns({ status: 'scheduled', scheduled_for: 2.minutes.ago }.merge(attrs)) # rubocop:disable Rails/SkipsModelValidations

  it 'marca el atorado; uno en orden o que todavía no toca, no' do
    stuck!(objective: '')
    expect(tracking.reload).not_to be_valid
    job.send(:fail_if_stuck, tracking.id)
    expect(tracking.reload).to have_attributes(status: 'failed', last_error: be_present)

    stuck!(objective: '', scheduled_for: 1.hour.from_now)
    job.send(:fail_if_stuck, tracking.id)
    expect(tracking.reload.status).to eq('scheduled')
  end
end
