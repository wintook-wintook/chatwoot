# Investigador de soporte · F7: la llamada al modelo (OpenAI, /v1/responses: los modelos nuevos ya no usan herramientas en
# /chat/completions). store: false = OpenAI no guarda la plática. Cada respuesta dice cuánto costó.
class Support::Investigator::Model
  API = URI('https://api.openai.com/v1/responses').freeze
  READ_TIMEOUT = 180
  OUTPUT_TOKENS = 8_000
  # USD por millón: entrada, entrada ya vista, salida (tarifa oficial, 24/12/2026).
  PRICES = { 'gpt-6-luna' => [0.10, 0.01, 0.50], 'gpt-6.1-terra' => [1.0, 0.05, 5.0], 'gpt-6.2-sol' => [2.0, 0.10, 10.0] }.freeze
  CACHE_WRITE = 1.25 # guardar lo leído para la siguiente vuelta cuesta esto por el precio de entrada
  DEFAULT = 'gpt-6.2-sol'.freeze
  RETRY = [429, 500, 502, 503, 504].freeze
  Unavailable = Class.new(StandardError)
  Reply = Struct.new(:items, :cost, keyword_init: true) do
    def calls = items.select { |item| item['type'] == 'function_call' }
    def text = items.select { |item| item['type'] == 'message' }.flat_map { |item| item['content'].to_a }.filter_map { |part| part['text'] }.join
  end

  def self.key
    Kontrolya::AiTrial.platform_key.presence ||
      Support::Escalation.portal&.account&.hooks&.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key').presence
  end

  attr_reader :name

  def initialize(name = DEFAULT)
    @name = name
    @prices = PRICES.fetch(name)
  end

  # last: ya no puede pedir herramientas; tiene que concluir.
  def call(instructions:, input:, tools:, schema:, last: false)
    body = { model: @name, instructions: instructions, input: input, tools: tools, tool_choice: last ? 'none' : 'auto', store: false,
             reasoning: { effort: 'medium' }, max_output_tokens: OUTPUT_TOKENS, text: { format: schema } }
    data = post(body)
    raise Unavailable, "respuesta #{data['status']}" unless data['status'] == 'completed'

    Reply.new(items: data['output'], cost: cost(data['usage'].to_h))
  end

  private

  def cost(usage)
    details = usage['input_tokens_details'].to_h
    cached = details['cached_tokens'].to_i
    written = details['cache_write_tokens'].to_i
    fresh = usage['input_tokens'].to_i - cached - written
    ((fresh * @prices[0]) + (written * @prices[0] * CACHE_WRITE) + (cached * @prices[1]) + (usage['output_tokens'].to_i * @prices[2])) / 1_000_000.0
  end

  def post(body, tries: 2)
    response = request(body)
    return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)
    raise Unavailable, "HTTP #{response.code}" unless RETRY.include?(response.code.to_i) && tries > 1

    sleep(2)
    post(body, tries: tries - 1)
  rescue Timeout::Error, SystemCallError, SocketError, OpenSSL::SSL::SSLError, JSON::ParserError => e
    raise Unavailable, e.class.name
  end

  def request(body)
    key = self.class.key || raise(Unavailable, 'sin llave de OpenAI')
    Net::HTTP.start(API.host, API.port, use_ssl: true, read_timeout: READ_TIMEOUT) do |http|
      message = Net::HTTP::Post.new(API, 'Authorization' => "Bearer #{key}", 'Content-Type' => 'application/json')
      message.body = body.to_json
      http.request(message).tap { |response| log_failure(response) }
    end
  end

  # Solo el tipo de error de OpenAI: el cuerpo puede repetir lo que se mandó.
  def log_failure(response)
    return if response.is_a?(Net::HTTPSuccess)

    Rails.logger.error("[investigador] OpenAI HTTP #{response.code}: #{response.body.to_s[/"code":\s*"([\w.-]+)"/, 1]}")
  end
end
