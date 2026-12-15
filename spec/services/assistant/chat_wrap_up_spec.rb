# frozen_string_literal: true

require 'rails_helper'

# Dali sin respuesta (2026-12-15): si se acaban las vueltas o la IA contesta vacío, se le pide una última respuesta sin
# funciones; el aviso de OpenAI solo sale cuando OpenAI de verdad no contestó. OpenAI no se llama: se simula post_raw.
RSpec.describe Assistant::Chat do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { AssistantThread.create!(account: account, user: user, archived: true, messages: []) }
  let(:chat) do
    described_class.new(thread: thread, grant: Access::Grant.for(AccountUser.find_by(account: account, user: user)),
                        zone: ActiveSupport::TimeZone['America/Mexico_City'])
  end
  let(:bodies) { [] }

  def answer(content) = { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => content } }] }

  def tool_call(num)
    { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => nil,
                                     'tool_calls' => [{ 'id' => "c#{num}", 'type' => 'function',
                                                        'function' => { 'name' => 'no_existe', 'arguments' => '{}' } }] } }] }
  end

  def stub_openai(*replies)
    allow(chat).to receive_messages(api_key: 'sk-prueba', ai_blocked?: false)
    allow(chat).to receive(:post_raw) do |_key, body|
      bodies << body
      replies.shift
    end
  end

  def reply_text(text) = chat.reply(text) && thread.reload.messages.last['content']

  it 'se acaban las vueltas: pide una última respuesta sin funciones' do
    stub_openai(*Array.new(described_class::MAX_ROUNDS) { |num| tool_call(num) }, answer('¿Cuál tarea quieres programar?'))
    expect(reply_text('Esa, programarla para mañana')).to eq('¿Cuál tarea quieres programar?')
    expect(bodies.last[:tool_choice]).to eq('none')
    expect(bodies.last[:messages].last[:content]).to include('Ya no puedes usar funciones')
  end

  it 'contesta vacío y tampoco termina: lo dice sin culpar a OpenAI' do
    stub_openai(answer(''), answer(''))
    expect(reply_text('Esa, programarla para mañana')).to eq(I18n.t('assistant.no_answer'))
  end

  it 'OpenAI no contesta: el aviso de OpenAI, como antes' do
    stub_openai(nil)
    expect(reply_text('Hola')).to eq(I18n.t('assistant.unavailable'))
  end

  it 'con respuesta normal no cambia nada' do
    stub_openai(answer('Listo, aquí está.'))
    expect(reply_text('Hola')).to eq('Listo, aquí está.')
    expect(bodies.size).to eq(1)
  end
end
