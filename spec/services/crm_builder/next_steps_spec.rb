# frozen_string_literal: true

require 'rails_helper'

# «Tus siguientes 3 pasos» después de construir.
RSpec.describe CrmBuilder::NextSteps do
  it 'se marcan solos cuando ya están' do
    account = create(:account)
    create(:user, account: account, role: :administrator)
    steps = described_class.new(account).call.to_h { |s| [s['key'], s['done']] }
    expect(steps).to eq('agent' => false, 'team' => false, 'clients' => false)

    create(:user, account: account)
    create(:contact, account: account)
    steps = described_class.new(account).call.to_h { |s| [s['key'], s['done']] }
    expect(steps).to include('team' => true, 'clients' => true)
  end
end
