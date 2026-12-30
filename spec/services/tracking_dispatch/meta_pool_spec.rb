# frozen_string_literal: true

require 'rails_helper'

# T-D26 (docs/dali_terceros_y_correo_plan.md §11): el límite diario de Meta es de la empresa, no del número.
RSpec.describe TrackingDispatch::MetaPool do
  let(:account) { create(:account) }

  before { Rails.cache.clear }

  def number(waba, owner: nil, account: self.account)
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    channel.update_columns(provider_config: channel.provider_config.merge('business_account_id' => waba)) # rubocop:disable Rails/SkipsModelValidations
    stub_request(:get, "https://graph.facebook.com/v20.0/#{waba}?fields=owner_business_info")
      .to_return(status: owner ? 200 : 500, body: { owner_business_info: { id: owner } }.to_json, headers: { 'Content-Type' => 'application/json' })
    channel.inbox
  end

  it 'junta los números de la misma WABA y los de otra WABA de la misma empresa' do
    first = number('w1', owner: 'empresa')
    second = number('w1', owner: 'empresa', account: create(:account))
    third = number('w2', owner: 'empresa')
    number('w3', owner: 'otra')

    expect(described_class.inbox_ids(first)).to eq([first.id, second.id, third.id].sort)
  end

  it 'si Meta no dice de quién es, solo la misma WABA' do
    first = number('w1')
    number('w2')
    expect(described_class.inbox_ids(first)).to eq([first.id])
  end
end
