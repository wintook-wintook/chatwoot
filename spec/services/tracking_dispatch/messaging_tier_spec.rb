# frozen_string_literal: true

require 'rails_helper'

# W0 (docs/dali_terceros_y_correo_plan.md §8): el tope diario con el campo vigente de Meta.
RSpec.describe TrackingDispatch::MessagingTier do
  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:url) { %r{graph.facebook.com/v20.0/#{channel.provider_config['phone_number_id']}\?fields=whatsapp_business_manager_messaging_limit} }

  def limit(body, status: 200)
    Rails.cache.clear
    stub_request(:get, url).to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
    described_class.daily_limit(channel.inbox)
  end

  it 'lee el nivel de la empresa, también el de 2,000' do
    expect(limit({ whatsapp_business_manager_messaging_limit: 'TIER_2K' })).to eq(2_000)
    expect(limit({ whatsapp_business_manager_messaging_limit: 'TIER_250' })).to eq(250)
  end

  it 'sin límite, sin dato o si Meta no contesta: sin tope, como antes' do
    expect(limit({ whatsapp_business_manager_messaging_limit: 'TIER_UNLIMITED' })).to be_nil
    expect(limit({ id: '1' })).to be_nil
    expect(limit({ error: { code: 1 } }, status: 500)).to be_nil
  end
end
