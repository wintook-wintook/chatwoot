# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S2 — lo sincronizado que se da de baja en el ERP se da de baja en Wintook.
RSpec.describe Crm::Sync::ArticleRetirement do
  let(:account) { create(:account) }
  let(:retirement) { described_class.new(account) }
  let(:reader) { instance_double(Crm::Sync::Readers::Contpaq, article_index: [{ 'erp_id' => '1', 'kit' => false }]) }

  before do
    { '1' => 'A', '2' => 'B', '3' => 'C', nil => 'D' }.each do |erp_id, sku|
      account.catalog_items.create!(name: "P#{sku}", sku: sku, price: 1, erp_id: erp_id, erp_synced_at: erp_id && Time.current)
    end
  end

  def ids(filters = {}) = retirement.rows(reader, filters).pluck('erp_id')

  it 'lista lo ligado que ya no está activo en el ERP; lo capturado en Wintook no' do
    expect(ids).to eq(%w[2 3])
    expect(ids(code: ' c ')).to eq(['3'])
    expect(ids(code: 'A')).to eq([])
    expect(ids(classification_id: '5')).to eq([])
  end

  it 'si el ERP no devuelve ningún activo, no da de baja nada' do
    allow(reader).to receive(:article_index).and_return([])
    expect(ids).to eq([])
  end

  it 'da de baja con su motivo y conserva la liga; ya no vuelve a salir' do
    retirement.write('erp_id' => '2')
    item = account.catalog_items.find_by!(erp_id: '2')
    expect(item).to have_attributes(status: 'inactive', active: false, suspended_on: Date.current, suspension_reason: described_class::REASON)
    expect(ids).to eq(['3'])
    expect { retirement.write('erp_id' => '77') }.to raise_error(Crm::Sync::Error)
    expect { retirement.write({}) }.to raise_error(Crm::Sync::Error)
  end

  it 'si el ERP lo reactiva, se trae aunque la fecha no lo pida' do
    retirement.write('erp_id' => '2')
    index = %w[1 2].map { |id| { 'erp_id' => id, 'kit' => false } }
    active = instance_double(Crm::Sync::Readers::Contpaq, article_index: index)
    allow(active).to receive(:articles) { |list| list }
    expect(Crm::Sync::ArticleSelection.new(account, active, before: 1.day.ago.iso8601).rows).to eq(['2'])
  end
end
