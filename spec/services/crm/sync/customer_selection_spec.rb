# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S3 — qué clientes del ERP se traen: primero los nunca sincronizados, luego los más viejos.
RSpec.describe Crm::Sync::CustomerSelection do
  let(:account) { create(:account) }
  let(:reader) { instance_double(Crm::Sync::Readers::Contpaq) }

  before do
    allow(reader).to receive(:customer_index).and_return(%w[1 2 3].map { |id| { 'erp_id' => id } })
    allow(reader).to receive(:customers) { |ids| ids.map { |id| { 'erp_id' => id } } }
    account.organizations.create!(name: 'Vieja', erp_id: '1', erp_synced_at: 3.days.ago)
    account.organizations.create!(name: 'Hoy', erp_id: '2', erp_synced_at: Time.current)
    account.organizations.create!(name: 'Baja', erp_id: '3', erp_synced_at: Time.current, status: :inactive,
                                  suspension_reason: Crm::Sync::CustomerRetirement::REASON)
  end

  def ids(filters = {}) = described_class.new(account, reader, filters).rows.pluck('erp_id')

  it 'antes de la fecha, los dados de baja por la sincronización cuentan como nunca sincronizados' do
    expect(ids(before: 1.day.ago.iso8601)).to eq(%w[3 1])
    expect(ids(before: 1.day.ago.iso8601, limit: 1)).to eq(['3'])
  end

  it 'con código trae ese aunque ya esté sincronizado' do
    allow(reader).to receive(:customer_index).with(code: 'C2').and_return([{ 'erp_id' => '2' }])
    expect(ids(code: 'C2')).to eq(['2'])
  end
end
