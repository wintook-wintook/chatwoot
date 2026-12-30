require 'rails_helper'

# T3 (docs/dali_terceros_y_correo_plan.md §4): lo que publica cada proveedor.
RSpec.describe Support::StatusPage do
  before { Rails.cache.clear }

  it 'lee cada página; si no contesta, no se sabe' do
    services = [{ id: 'whatsapp-business-api', services: [{ name: 'Cloud API', status: 'Major disruptions' }] },
                { id: 'messenger', services: [{ name: 'Platform', status: 'No known issues' }] }]
    stub_request(:get, described_class::META).to_return(status: 200, body: services.to_json)
    stub_request(:get, /status.twilio.com/).to_return(status: 200, body: { status: { indicator: 'maintenance' } }.to_json)
    stub_request(:get, /status.openai.com/).to_return(status: 500)
    stub_request(:get, /appsstatus/).to_return(status: 200, body: [{ affected_products: [{ title: 'Google Calendar' }] }].to_json)
    expect(%w[whatsapp facebook_page twilio openai google telegram].map { |name| described_class.trouble?(name) })
      .to eq([true, false, false, nil, true, nil])
  end
end
