# frozen_string_literal: true

require 'rails_helper'

# Tablero de control (BI0) — el consumo de IA por día, quién y modelo, con su costo estimado.
RSpec.describe Kontrolya::AiUsage do
  let(:account) { create(:account) }

  def response(body)
    Net::HTTPOK.new('1.1', '200', 'OK').tap do |r|
      r.instance_variable_set(:@read, true)
      r.instance_variable_set(:@body, body.to_json)
    end
  end

  it 'suma usos, tokens y costo en un solo renglón por día, quién y modelo' do
    body = { model: 'gpt-4o-mini-2024-07-18', usage: { prompt_tokens: 1_000_000, completion_tokens: 0 } }
    2.times { described_class.record(account, response(body), 'dali') }

    row = account.ai_usage_dailies.sole
    expect(row).to have_attributes(source: 'dali', model: 'gpt-4o-mini', calls: 2, prompt_tokens: 2_000_000)
    expect(row.cost_usd.to_f).to eq(0.3)
  end

  it 'cuenta también lo que contesta /responses' do
    described_class.record(account, response({ model: 'gpt-6.2-sol', usage: { input_tokens: 1_000_000, output_tokens: 100_000 } }), 'dali')
    expect(account.ai_usage_dailies.sole).to have_attributes(prompt_tokens: 1_000_000, completion_tokens: 100_000, cost_usd: 3)
  end

  it 'sabe quién la usó por la clase' do
    expect(described_class.source_for(Assistant::Chat)).to eq('dali')
    expect(described_class.source_for(Cases::Ai::Classifier)).to eq('cases')
  end
end
