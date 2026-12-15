# frozen_string_literal: true

require 'rails_helper'

# «Pruébalo y lanza»: «Hacerle una cotización» sin nada en la oferta se avisa (2026-12-15).
RSpec.describe TrackingCampaigns::OfferProducts do
  let(:quote) { { 'quote' => { 'mode' => 'draft' } } }

  it 'avisa si cotiza y la oferta no tiene productos' do
    expect(described_class.quote_problem({ 'kind' => 'offer', 'offer_goal' => 'relay' }, quote).first).to eq('warning')
    expect(described_class.quote_problem({ 'kind' => 'reactivate', 'products' => [] }, quote)).to be_present
  end

  it 'con productos, sin cotizar o en otros tipos, nada' do
    expect(described_class.quote_problem({ 'kind' => 'offer', 'products' => [{ 'catalog_item_id' => 3 }] }, quote)).to be_nil
    expect(described_class.quote_problem({ 'kind' => 'offer' }, { 'quote' => { 'mode' => 'off' } })).to be_nil
    expect(described_class.quote_problem({ 'kind' => 'offer', 'offer_goal' => 'appointment' }, quote)).to be_nil
    expect(described_class.quote_problem({ 'kind' => 'invite' }, quote)).to be_nil
  end
end
