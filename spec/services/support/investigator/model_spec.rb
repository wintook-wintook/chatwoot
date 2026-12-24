require 'rails_helper'

RSpec.describe Support::Investigator::Model do
  let(:api) { 'https://api.openai.com/v1/responses' }
  let(:ask) { described_class.new('gpt-6.2-sol').call(instructions: 'x', input: [], tools: [], schema: {}, last: true) }

  before do
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('llave')
    allow_any_instance_of(described_class).to receive(:sleep) # rubocop:disable RSpec/AnyInstance
  end

  it 'contesta y calcula el costo, con lo que ya había visto más barato' do
    usage = { input_tokens: 1_000_000, output_tokens: 100_000, input_tokens_details: { cached_tokens: 500_000, cache_write_tokens: 100_000 } }
    output = [{ type: 'reasoning' }, { type: 'message', content: [{ type: 'output_text', text: '{}' }] }]
    request = stub_request(:post, api).with(body: hash_including(store: false, tool_choice: 'none'))
                                      .to_return(body: { status: 'completed', output: output, usage: usage }.to_json)
    expect(ask).to have_attributes(text: '{}', calls: [], cost: be_within(0.0001).of(0.8 + 0.25 + 0.05 + 1.0))
    expect(request).to have_been_requested
  end

  it 'reintenta una vez si OpenAI está ocupado y si no, lo dice sin el cuerpo' do
    stub_request(:post, api).to_return({ status: 429 }, { body: { status: 'completed', output: [], usage: {} }.to_json })
    expect(ask.text).to eq('')
    stub_request(:post, api).to_return(status: 400, body: { error: { code: 'bad', message: 'dato privado' } }.to_json)
    expect { described_class.new.call(instructions: 'x', input: [], tools: [], schema: {}) }.to raise_error(described_class::Unavailable, 'HTTP 400')
    stub_request(:post, api).to_return(body: { status: 'incomplete' }.to_json)
    expect do
      described_class.new.call(instructions: 'x', input: [], tools: [], schema: {})
    end.to raise_error(described_class::Unavailable, /incomplete/)
  end
end
