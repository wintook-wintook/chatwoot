# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S2 — filtros de la pestaña Artículos (master2 syncUM + getSyncData 'articulos').
RSpec.describe Crm::Sync::ArticleSelection do
  let(:account) { create(:account) }
  let(:reader) { instance_double(Crm::Sync::Readers::Contpaq) }
  let(:index) { [['1', true], ['2', false], ['3', false], ['4', false], ['5', false]].map { |id, kit| { 'erp_id' => id, 'kit' => kit } } }

  before do
    allow(reader).to receive(:article_index).and_return(index)
    allow(reader).to receive(:articles) { |ids| ids }
    { '2' => 2.days.ago, '3' => 5.days.ago, '4' => Time.current }.each do |erp_id, time|
      account.catalog_items.create!(name: "P#{erp_id}", price: 1, erp_id: erp_id, erp_synced_at: time)
    end
  end

  def ids(filters = {}) = described_class.new(account, reader, filters).rows

  it 'primero los nunca sincronizados, luego del más viejo al más nuevo, y los kits al final' do
    expect(ids(before: 1.hour.ago.iso8601)).to eq(%w[5 3 2 1])
    expect(ids(before: 3.days.ago.iso8601)).to eq(%w[5 3 1])
    expect(ids(before: 1.hour.ago.iso8601, limit: '2')).to eq(%w[5 3])
  end

  it 'por código no ve la fecha; la clasificación llega al ERP' do
    allow(reader).to receive(:article_index).with(code: 'X', classification_id: '7').and_return([{ 'erp_id' => '4', 'kit' => false }])
    expect(ids(code: ' X ', classification_id: '7', before: 1.day.ago.iso8601)).to eq(['4'])
  end

  it 'rechaza filtros inválidos y, sin pendientes, no vuelve a leer el ERP' do
    expect { ids(before: 'ayer') }.to raise_error(Crm::Sync::Error, /fecha/)
    expect { ids(limit: '0') }.to raise_error(Crm::Sync::Error, /cantidad/)
    allow(reader).to receive(:article_index).and_return([])
    expect(ids).to eq([])
    expect(reader).not_to have_received(:articles)
  end
end
