# frozen_string_literal: true

# ================================================================================
# @tickets_cases 3A — Infraestructura de IA
# ================================================================================
# Servicio base: Cases::Ai::BaseService
#
# Cliente común de chat-completion para todas las acciones de IA del Gestor de
# Tickets (clasificación, respuesta sugerida, resumen, etc.). Centraliza:
#   - obtención de la API key (reusa el hook `openai` de la cuenta, igual que KBase)
#   - llamada de chat-completion (modelo gpt-4o-mini por env)
#   - salida estructurada JSON (response_format json_object) → parseo seguro
#   - tolerancia a fallos: cualquier error/timeout devuelve nil y NO rompe el flujo
#
# Las subclases (Cases::Ai::Classifier, etc.) solo definen el prompt y qué hacen
# con la respuesta.
# ================================================================================

class Cases::Ai::BaseService
  API_URL = 'https://api.openai.com/v1/chat/completions'
  EMBEDDINGS_URL = 'https://api.openai.com/v1/embeddings'
  EMBEDDING_MODEL = 'text-embedding-3-small'
  DEFAULT_MODEL = 'gpt-4o-mini'
  READ_TIMEOUT = 45

  def initialize(account:)
    @account = account
  end

  # ¿La cuenta puede usar IA? (su key, o la de Kontrolya en sus días incluidos y bajo el tope; no gasta un uso)
  def available?
    Kontrolya::AiTrial.available?(@account)
  end

  protected

  # Llama a la API de chat-completion.
  #   system: instrucción de sistema (rol/comportamiento)
  #   user:   contenido del usuario (los datos del ticket)
  #   json:   si true, exige salida JSON y la parsea a Hash (nil si no parsea)
  # Devuelve el contenido (String) o el Hash parseado, o nil ante cualquier fallo.
  def chat(system:, user:, json: false, temperature: 0.2, max_tokens: 600)
    key = api_key
    return nil if key.blank? || ai_blocked?

    body = {
      model: model,
      messages: [
        { role: 'system', content: system },
        { role: 'user',   content: user }
      ],
      temperature: temperature,
      max_tokens: max_tokens
    }
    body[:response_format] = { type: 'json_object' } if json

    content = post(key, body)
    return nil if content.blank?

    json ? safe_parse(content) : content
  end

  # Genera el embedding (vector 1536) de un texto, para búsqueda semántica en
  # knowledge_items. Devuelve el array o nil ante cualquier fallo.
  def embed(text)
    key = api_key
    return nil if key.blank? || text.blank?

    require 'net/http'
    uri               = URI(EMBEDDINGS_URL)
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = true
    http.read_timeout = 15

    request                  = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{key}"
    request['Content-Type']  = 'application/json'
    request.body             = { model: EMBEDDING_MODEL, input: text }.to_json

    response = http.request(request)
    return nil unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig('data', 0, 'embedding')
  rescue StandardError => e
    Rails.logger.error("[Cases::Ai] embedding error: #{e.message}")
    nil
  end

  # Embeddings en lote (una sola llamada). Recibe un array de textos y devuelve un
  # array de vectores en el MISMO orden (la API conserva el orden por `index`), o
  # nil ante cualquier fallo.
  def embed_batch(texts) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    key = api_key
    return nil if key.blank? || texts.blank?

    require 'net/http'
    uri               = URI(EMBEDDINGS_URL)
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = true
    http.read_timeout = 30

    request                  = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{key}"
    request['Content-Type']  = 'application/json'
    request.body             = { model: EMBEDDING_MODEL, input: texts }.to_json

    response = http.request(request)
    return nil unless response.is_a?(Net::HTTPSuccess)

    data = JSON.parse(response.body)['data']
    return nil if data.blank?

    data.sort_by { |d| d['index'] }.map { |d| d['embedding'] } # rubocop:disable Rails/Pluck
  rescue StandardError => e
    Rails.logger.error("[Cases::Ai] batch embedding error: #{e.message}")
    nil
  end

  private

  def post(key, body) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    require 'net/http'

    url, body         = Kontrolya::OpenaiRequest.build(body)
    uri               = URI(url)
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = true
    http.read_timeout = read_timeout

    request                  = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{key}"
    request['Content-Type']  = 'application/json'
    request.body             = body.to_json

    response = http.request(request)
    ai_health(response)
    unless response.is_a?(Net::HTTPSuccess)
      Rails.logger.error("[Cases::Ai] OpenAI HTTP #{response.code}: #{response.body.to_s[0, 300]}")
      return nil
    end
    Kontrolya::OpenaiRequest.reply(JSON.parse(response.body)).dig('choices', 0, 'message', 'content')&.strip
  rescue StandardError => e
    Rails.logger.error("[Cases::Ai] OpenAI error: #{e.message}")
    nil
  end

  def safe_parse(content)
    JSON.parse(content)
  rescue JSON::ParserError => e
    Rails.logger.error("[Cases::Ai] JSON parse error: #{e.message} — #{content.to_s[0, 200]}")
    nil
  end

  # Aviso rojo «la IA está detenida» (Kontrolya::AiHealth): lo deja la respuesta real de OpenAI, sin revisar aparte.
  # 2026-12-11 (Tablero de control, BI0): la misma respuesta suma el consumo de IA del día (Kontrolya::AiUsage).
  def ai_health(response)
    Kontrolya::AiHealth.record(@account, response)
    Kontrolya::AiUsage.record(@account, response, Kontrolya::AiUsage.source_for(self.class))
  end

  # Sin saldo o con la llave mala, no se llama a OpenAI durante la pausa.
  def ai_blocked? = Kontrolya::AiHealth.blocked?(@account)

  # Un agente o Dali quiso contestar y no hubo llave: por qué (sin conectar, terminaron los días, tope del día).
  def ai_missing_key! = Kontrolya::AiHealth.missing_key!(@account)

  # Lo que dice Dali (o el Constructor) cuando no pudo contestar: la causa del aviso rojo si la hay, si no `fallback`.
  def ai_unavailable_text(fallback)
    cause = Kontrolya::AiHealth.current(@account).to_h['cause']
    cause ? I18n.t("ai_health.dali.#{cause}") : I18n.t(fallback)
  end

  # ¿No hay llave? (y deja la causa para el aviso)
  def ai_key_missing?
    return false if api_key.present?

    ai_missing_key!
    true
  end

  # Cuánto esperar a OpenAI; un servicio con mucho texto (p. ej. ConversationAnalyst) lo sube.
  def read_timeout
    READ_TIMEOUT
  end

  def model
    ENV.fetch('OPENAI_GPT_MODEL', DEFAULT_MODEL)
  end

  # Cada cuenta usa su propia integración OpenAI (sin fallback a ENV global, multi-tenant). La cuenta recién registrada
  # usa la de Kontrolya en sus días incluidos (Kontrolya::AiTrial); se lee una vez por servicio = un uso del tope diario.
  def api_key
    return @api_key if defined?(@api_key)

    @api_key = Kontrolya::AiTrial.key_for(@account)
  end
end
