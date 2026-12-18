# frozen_string_literal: true

require 'rails_helper'

# Un agente cuya hoja se borró (2026-12-17, lo reportó un lote de seminuevos): se avisa en su tarjeta y en su asistente.
RSpec.describe Motor2::SourceMap do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:sheet) { account.knowledge_sources.create!(name: 'INVENTARIO', source_type: 'google_sheet', status: 'active') }

  it 'dice las que ya no existen; las predefinidas, el Catálogo y el Inventario no cuentan' do
    key = "google_sheet:#{sheet.id}"
    expect(described_class.new(account).missing([key, 'canned_response', 'catalog', 'units', nil])).to eq([])

    agent = Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Autos', sources: [key], settings: { 'price_source' => key } },
                                        user: admin).save
    expect(Motor2::Functions::AgentJson.call(agent)[:missing_sources]).to eq([])
    sheet.destroy!
    expect(Motor2::Functions::AgentJson.call(agent.reload)[:missing_sources]).to eq([key])
  end
end
