# frozen_string_literal: true

# Cambio de modelos (docs/cambio_modelos_openai_plan.md §4): quien llama a OpenAI sigue armando su cuerpo como siempre (formato de
# /chat/completions, con temperature y max_tokens) y lee la respuesta como siempre; aquí se adapta a lo que admite cada modelo.
#   url, body = Kontrolya::OpenaiRequest.build(cuerpo)     a dónde y qué mandar
#   Kontrolya::OpenaiRequest.reply(json)                   la respuesta, siempre con choices/message y usage
# Lo medido el 31/12/2026: gpt-6 no admite max_tokens; temperature, solo sin razonar; herramientas razonando, solo en /responses. Los
# modelos anteriores pasan igual, hasta su fecha de apagado (AiModels.current).
module Kontrolya::OpenaiRequest
  CHAT = 'https://api.openai.com/v1/chat/completions'
  RESPONSES = 'https://api.openai.com/v1/responses'
  REASONS = /\Agpt-6/
  # Lo que razona cuenta como salida: sin este espacio la respuesta saldría cortada o vacía.
  ROOM_TO_REASON = 4_000
  FUNCTION = { 'type' => 'function', 'strict' => false }.freeze

  module_function

  def build(body)
    body = body.deep_stringify_keys
    body['model'] = AiModels.current(body['model'])
    effort = body.delete('reasoning_effort')
    return [CHAT, body] unless body['model'].match?(REASONS)

    effort ||= AiModels.effort(body['model'])
    body['tools'].present? && effort != 'none' ? [RESPONSES, responses_body(body, effort)] : [CHAT, chat_body(body, effort)]
  end

  def reply(data)
    return data unless data.is_a?(Hash) && data['output'].is_a?(Array)

    { 'model' => data['model'], 'usage' => usage(data['usage'].to_h),
      'choices' => [{ 'finish_reason' => data['status'] == 'completed' ? 'stop' : 'length', 'message' => message(data['output']) }] }
  end

  # El uso con los nombres de /chat/completions, venga de donde venga.
  def usage(used)
    return used if used.key?('prompt_tokens') || used.empty?

    { 'prompt_tokens' => used['input_tokens'], 'completion_tokens' => used['output_tokens'],
      'prompt_tokens_details' => { 'cached_tokens' => used.dig('input_tokens_details', 'cached_tokens').to_i } }
  end

  def chat_body(body, effort)
    limit = body.delete('max_tokens')
    body.delete('temperature') unless effort == 'none'
    body['max_completion_tokens'] = room(limit, effort) if limit
    body.merge('reasoning_effort' => effort, 'messages' => body['messages'].map { |message| without_output(message) })
  end

  # store: false = OpenAI no guarda la plática; por eso lo que razonó regresa cifrado y se le vuelve a mandar.
  def responses_body(body, effort)
    { 'model' => body['model'], 'input' => body['messages'].flat_map { |message| input(message) }, 'store' => false,
      'tools' => body['tools'].map { |tool| FUNCTION.merge(tool['function']) },
      'tool_choice' => body['tool_choice'], 'reasoning' => { 'effort' => effort }, 'include' => ['reasoning.encrypted_content'],
      'max_output_tokens' => (room(body['max_tokens'], effort) if body['max_tokens']), 'text' => text_format(body['response_format']) }.compact
  end

  def room(limit, effort) = effort == 'none' ? limit : limit + ROOM_TO_REASON

  def text_format(format)
    return if format.blank?

    { 'format' => format['type'] == 'json_schema' ? { 'type' => 'json_schema' }.merge(format['json_schema']) : format }
  end

  def input(message)
    return [tool_result(message)] if message['role'] == 'tool'

    calls = message['tool_calls'].to_a
    return calls.first['output'] if calls.first&.key?('output')

    text = message['content'].present? ? [message.slice('role', 'content')] : []
    text + calls.map { |call| { 'type' => 'function_call', 'call_id' => call['id'] }.merge(call['function'].slice('name', 'arguments')) }
  end

  def tool_result(message)
    { 'type' => 'function_call_output', 'call_id' => message['tool_call_id'], 'output' => message['content'].to_s }
  end

  # La primera herramienta lleva la salida completa (con lo que razonó): quien llama guarda tool_calls y aquí se le regresa a OpenAI.
  def message(output)
    calls = output.select { |item| item['type'] == 'function_call' }.map do |item|
      { 'id' => item['call_id'], 'type' => 'function', 'function' => item.slice('name', 'arguments') }
    end
    calls.first['output'] = output if calls.any?
    { 'role' => 'assistant', 'content' => said(output), 'tool_calls' => calls.presence }.compact
  end

  def said(output)
    parts = output.select { |item| item['type'] == 'message' }.flat_map { |item| item['content'].to_a }
    parts.filter_map { |part| part['text'] || part['refusal'] }.join.presence
  end

  def without_output(message)
    return message if message['tool_calls'].blank?

    message.merge('tool_calls' => message['tool_calls'].map { |call| call.except('output') })
  end
end
