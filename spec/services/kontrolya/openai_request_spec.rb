# frozen_string_literal: true

require 'rails_helper'

# docs/cambio_modelos_openai_plan.md M1: el mismo cuerpo de siempre, adaptado a lo que admite cada modelo (medido el 31/12/2026).
RSpec.describe Kontrolya::OpenaiRequest do
  include ActiveSupport::Testing::TimeHelpers

  let(:tool) { { type: 'function', function: { name: 'revisar', description: 'Revisa', parameters: { type: 'object', properties: {} } } } }
  let(:body) { { model: model, messages: [{ role: 'user', content: 'Hola' }], temperature: 0.2, max_tokens: 700 } }

  before { travel_to(Time.zone.parse('2026-12-31 12:00')) }

  describe 'los modelos de antes' do
    let(:model) { 'gpt-4o' }

    it 'pasa igual hasta la víspera de su apagado; luego usa el reemplazo' do
      url, sent = described_class.build(body.merge(tools: [tool], reasoning_effort: 'low'))
      expect(url).to eq(described_class::CHAT)
      expect(sent).to eq(body.merge(tools: [tool]).deep_stringify_keys)

      expect(AiModels.current('gpt-3.5-turbo')).to eq('gpt-6-luna') # este ya no existe

      travel_to(Time.zone.parse('2027-01-13 12:00'))
      _, sent = described_class.build(body)
      expect(sent).to include('model' => 'gpt-6-luna', 'max_completion_tokens' => 700, 'reasoning_effort' => 'none')
    end
  end

  describe 'gpt-6-luna sin razonar' do
    let(:model) { 'gpt-6-luna' }

    it 'va por chat, con sus nombres; si razona, sin temperature y con espacio para razonar' do
      url, sent = described_class.build(body.merge(tools: [tool]))
      expect(url).to eq(described_class::CHAT)
      expect(sent).to include('temperature' => 0.2, 'max_completion_tokens' => 700, 'reasoning_effort' => 'none')
      expect(sent).not_to have_key('max_tokens')

      _, sent = described_class.build(body.merge(reasoning_effort: 'low'))
      expect(sent).to include('max_completion_tokens' => 4700, 'reasoning_effort' => 'low')
      expect(sent).not_to have_key('temperature')
    end
  end

  describe 'gpt-6.2-sol con herramientas' do
    let(:model) { 'gpt-6.2-sol' }
    let(:output) do
      [{ 'type' => 'reasoning', 'encrypted_content' => 'xyz' },
       { 'type' => 'function_call', 'call_id' => 'c1', 'name' => 'revisar', 'arguments' => '{}' }]
    end

    it 'va por responses, sin guardar la plática, y regresa lo que razonó' do
      message = described_class.reply({ 'status' => 'completed', 'output' => output }).dig('choices', 0, 'message')
      expect(message['tool_calls'].first).to include('id' => 'c1', 'function' => { 'name' => 'revisar', 'arguments' => '{}' })

      messages = [{ role: 'system', content: 'Reglas' }, message.slice('role', 'content', 'tool_calls'),
                  { role: 'tool', tool_call_id: 'c1', content: '{"ok":true}' }]
      url, sent = described_class.build(body.merge(tools: [tool], tool_choice: 'auto', messages: messages))
      expect(url).to eq(described_class::RESPONSES)
      expect(sent).to include('store' => false, 'reasoning' => { 'effort' => 'low' }, 'max_output_tokens' => 4700, 'tool_choice' => 'auto')
      expect(sent.keys).not_to include('temperature', 'max_tokens', 'messages')
      expect(sent['tools'].first).to include('type' => 'function', 'name' => 'revisar')
      expect(sent['input']).to eq([{ 'role' => 'system', 'content' => 'Reglas' }, *output,
                                   { 'type' => 'function_call_output', 'call_id' => 'c1', 'output' => '{"ok":true}' }])
    end

    it 'un formato JSON sin herramientas va por chat; con ellas cambia de lugar' do
      format = { type: 'json_schema', json_schema: { name: 'x', strict: true, schema: {} } }
      expect(described_class.build(body.merge(response_format: format)).first).to eq(described_class::CHAT)
      _, sent = described_class.build(body.merge(response_format: format, tools: [tool]))
      expect(sent['text']).to eq('format' => { 'type' => 'json_schema', 'name' => 'x', 'strict' => true, 'schema' => {} })
    end

    it 'la respuesta se lee como siempre, con su uso' do
      said = { 'status' => 'completed', 'model' => 'gpt-6.2-sol', 'usage' => { 'input_tokens' => 10, 'output_tokens' => 5 },
               'output' => [{ 'type' => 'message', 'content' => [{ 'type' => 'output_text', 'text' => 'Listo' }] }] }
      expect(described_class.reply(said)).to include(
        'choices' => [{ 'finish_reason' => 'stop', 'message' => { 'role' => 'assistant', 'content' => 'Listo' } }],
        'usage' => include('prompt_tokens' => 10, 'completion_tokens' => 5)
      )
      expect(described_class.reply({ 'choices' => [] })).to eq('choices' => [])
    end
  end

  it 'una herramienta pedida por chat se le regresa sin nada de más' do
    messages = [{ 'role' => 'assistant', 'tool_calls' => [{ 'id' => 'c1', 'function' => {}, 'output' => [] }] }]
    _, sent = described_class.build({ model: 'gpt-6-luna', messages: messages, tools: [tool] })
    expect(sent['messages'].first['tool_calls']).to eq([{ 'id' => 'c1', 'function' => {} }])
  end
end
