# frozen_string_literal: true

require 'rails_helper'

# Reactivar dentro de Vender productos (2026-12-15): con la audiencia «Clientes que ya no compran» (brief winback) la IA
# habla como en Reactivar (cliente de antes, lo último que compró); sin ella, Vender productos queda igual.
RSpec.describe TrackingCampaigns::CampaignKit do
  it 'Reactivar ya no se elige aparte, pero sigue existiendo' do
    expect(described_class::CHOOSABLE).not_to include('reactivate')
    expect(described_class::KINDS).to include('reactivate')
    expect(CrmBuilder::ExtraPieces::CAMPAIGN_KINDS).not_to include('reactivate')
  end

  it 'guarda winback solo en Vender productos' do
    expect(TrackingCampaigns::Motor2Brief.brief('kind' => 'offer', 'offer_what' => 'x', 'winback' => true)['winback']).to be(true)
    expect(TrackingCampaigns::Motor2Brief.brief('kind' => 'offer', 'offer_what' => 'x')).not_to have_key('winback')
    expect(TrackingCampaigns::Motor2Brief.brief('kind' => 'invite', 'winback' => true)).not_to have_key('winback')
  end

  it 'con winback escribe como Reactivar; sin él, como Vender productos' do
    expect(described_class.voice('kind' => 'offer', 'winback' => true)).to eq('reactivate')
    expect(described_class.voice('kind' => 'offer')).to eq('offer')
    expect(described_class.voice('kind' => 'reactivate')).to eq('reactivate')
  end

  it 'el vendedor lo saluda como cliente de antes y sabe qué compró' do
    account = create(:account)
    contact = create(:contact, account: account)
    allow(TrackingCampaigns::ContactFacts).to receive(:new).and_return(instance_double(TrackingCampaigns::ContactFacts,
                                                                                       lines: ['- Lo último que compró: Minisplit']))
    conversation = instance_double(Conversation, contact: contact)
    seller = lambda do |answers|
      config = instance_double(Motor2::Config, answers: answers, account: account)
      Motor2::Functions::CampaignSeller.new(config)
    end
    winback = seller.call('purpose' => 'offer', 'winback' => true)
    expect(winback.offer_block).to include('REACTIVAR')
    expect(winback.send(:contact_block, conversation)).to include('Minisplit')
    plain = seller.call('purpose' => 'offer')
    expect(plain.offer_block).to include('OFRECER')
    expect(plain.send(:contact_block, conversation)).to eq('')
  end
end
