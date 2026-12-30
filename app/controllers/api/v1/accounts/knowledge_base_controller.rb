# @knowledge_sources
# Controlador para la base de conocimiento semántica.
# Endpoints: CRUD de fuentes + búsqueda semántica por similitud coseno.
class Api::V1::Accounts::KnowledgeBaseController < Api::V1::Accounts::BaseController
  before_action :set_source, only: %i[update destroy sync purpose]

  # `directive` solo soporta @buscar_predefinidas SIN argumento (sin GRUPO): se valida
  # por match exacto, no por include?, para rechazar con 422 en vez de aceptar en
  # silencio una sintaxis cuyo grupo después se ignoraría. Contrato ya entregado a
  # Daiko con este alcance — ver artifact "Contrato buscar_predefinidas".
  SUPPORTED_DIRECTIVE = /\A@buscar_predefinidas\z/i

  # GET /api/v1/accounts/:account_id/knowledge_base/items
  def items
    items = current_account.knowledge_items.order(updated_at: :desc)
    items = items.where(knowledge_source_id: params[:knowledge_source_id]) if params[:knowledge_source_id].present?
    items = items.where(source_type: params[:source_type]) if params[:source_type].present?
    items = items.where("metadata->>'category' = ?", params[:category_id].to_s) if params[:category_id].present?
    items = items.where('content ILIKE ? OR title ILIKE ?', "%#{params[:search]}%", "%#{params[:search]}%") if params[:search].present?

    total = items.count
    page = [params[:page].to_i, 1].max
    per_page = params[:per_page].to_i.clamp(1, 100)
    per_page = 5 if per_page.zero?

    render json: {
      items: items.offset((page - 1) * per_page).limit(per_page).map { |i| item_json(i) },
      total: total
    }
  end

  # GET /api/v1/accounts/:account_id/knowledge_base/item_categories?knowledge_source_id=X
  # Devuelve las categorías distintas presentes en los items de una fuente.
  def item_categories
    items = current_account.knowledge_items.where("metadata ? 'category'")
    items = items.where(knowledge_source_id: params[:knowledge_source_id]) if params[:knowledge_source_id].present?

    cats = items
           .pluck(Arel.sql("DISTINCT metadata->>'category', metadata->>'category_name'"))
           .filter_map { |id, name| { id: id, name: name.presence || id } if id.present? }
           .sort_by { |c| c[:name] }

    render json: { categories: cats }
  end

  # GET /api/v1/accounts/:account_id/knowledge_base/sources
  def sources
    ensure_default_sources
    # Orden: Respuestas predefinidas → Centro de Ayuda → resto (Discourse, etc.)
    order = Arel.sql(
      "CASE source_type WHEN 'canned_response' THEN 0 WHEN 'article' THEN 1 ELSE 2 END, created_at"
    )
    # openai_configured: el front avisa/deshabilita el sync si la cuenta no tiene integración OpenAI.
    configured = openai_api_key.present?
    about = source_map_by_id
    list = current_account.knowledge_sources.order(order).map do |source|
      source.as_json.merge(openai_configured: configured, purpose: source.config.to_h['purpose'], about_auto: about[source.id])
    end
    render json: list
  end

  # PATCH /api/v1/accounts/:account_id/knowledge_base/sources/:id/purpose  { purpose }
  # «¿Qué hay aquí y para qué sirve?»: lo lee el agente 2.0 para saber en qué fuente buscar cada
  # cosa (Motor2::SourceMap). Vacío = lo que se calcula solo de lo que tiene dentro.
  def purpose
    text = Motor2::SourceMap.clean_purpose(params[:purpose])
    @source.update!(config: @source.config.to_h.merge('purpose' => text.presence).compact)
    render json: @source.as_json.merge(purpose: text.presence, about_auto: source_map_by_id[@source.id])
  end

  # POST /api/v1/accounts/:account_id/knowledge_base/sources
  def create_source
    attrs = source_params.to_h
    if %w[google_doc google_sheet].include?(attrs[:source_type]) && !current_account.feature_enabled?('google_calendar')
      return render json: { errors: ['Activa la integración de Google (Calendario) para esta cuenta antes de usar fuentes de Google Doc o Sheets.'] },
                    status: :unprocessable_entity
    end

    if attrs[:source_type] == 'google_doc'
      error = google_doc_precheck(attrs[:config])
      return render json: { errors: [error] }, status: :unprocessable_entity if error

      attrs[:config] = build_google_doc_config(attrs[:config])
    elsif attrs[:source_type] == 'google_sheet'
      error = google_sheet_precheck(attrs[:config])
      return render json: { errors: [error] }, status: :unprocessable_entity if error

      attrs[:config] = build_google_sheet_config(attrs[:config])
    end

    source = current_account.knowledge_sources.new(attrs)
    if source.save
      # Discourse se consulta en vivo; Docs/Sheets se vectorizan o indexan: sync inicial.
      enqueue_google_doc_sync(source) if source.source_type == 'google_doc'
      enqueue_google_sheet_sync(source) if source.source_type == 'google_sheet'
      render json: source, status: :created
    else
      render json: { errors: source.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # PATCH /api/v1/accounts/:account_id/knowledge_base/sources/:id
  def update
    attrs = source_params.to_h
    # Para fuentes Google, reconstruir el config (file_id, integración, live...) y
    # fusionarlo sobre el actual, para no perder claves internas (modified_time, etc.)
    # ni el file_id al editar desde la UI.
    if %w[google_doc google_sheet].include?(@source.source_type) && attrs[:config].present?
      rebuilt = @source.source_type == 'google_doc' ? build_google_doc_config(attrs[:config]) : build_google_sheet_config(attrs[:config])
      attrs[:config] = @source.config.merge(rebuilt)
    end

    if @source.update(attrs)
      render json: @source
    else
      render json: { errors: @source.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # DELETE /api/v1/accounts/:account_id/knowledge_base/sources/:id
  def destroy
    @source.destroy
    head :no_content
  end

  # POST /api/v1/accounts/:account_id/knowledge_base/sources/:id/sync
  def sync
    case @source.source_type
    when 'canned_response'
      return render_openai_required if openai_api_key.blank?

      sync_canned_responses
      render json: { message: 'Sincronización iniciada' }
    when 'article'
      return render_openai_required if openai_api_key.blank?

      # Re-vectoriza todos los artículos del Centro de Ayuda (incluye los aún sin vectorizar).
      sync_articles
      render json: { message: 'Sincronización iniciada' }
    when 'discourse'
      # Discourse se busca en vivo vía el plugin Discourse AI; no hay sync local.
      render json: { message: 'Las fuentes Discourse se consultan en vivo; no requieren sincronización.' }
    when 'google_doc'
      return render_openai_required if openai_api_key.blank?
      return render_google_required if google_integration.blank?

      enqueue_google_doc_sync(@source)
      render json: { message: 'Sincronización iniciada' }
    when 'google_sheet'
      return render_openai_required if openai_api_key.blank?
      return render_google_required if google_integration.blank?

      enqueue_google_sheet_sync(@source)
      render json: { message: 'Sincronización iniciada' }
    else
      render json: { message: 'Sincronización iniciada' }
    end
  end

  # POST /api/v1/accounts/:account_id/knowledge_base/discourse_categories
  def discourse_categories
    url          = params[:url].to_s.chomp('/')
    api_key      = params[:api_key].to_s
    api_username = params[:api_username].presence || 'system'

    return render json: { error: 'url requerida' }, status: :bad_request if url.blank?

    uri  = URI("#{url}/categories.json")
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = uri.scheme == 'https'
    http.open_timeout = 8
    http.read_timeout = 10

    request = Net::HTTP::Get.new(uri)
    request['Api-Key']      = api_key if api_key.present?
    request['Api-Username'] = api_username
    request['Content-Type'] = 'application/json'

    response = http.request(request)
    unless response.is_a?(Net::HTTPSuccess)
      msg = if response.is_a?(Net::HTTPForbidden) || response.is_a?(Net::HTTPUnauthorized)
              'API Key inválida o sin permisos suficientes en Discourse.'
            else
              "Discourse respondió con error #{response.code}. Verifica la URL."
            end
      return render json: { error: msg }, status: :unprocessable_entity
    end

    data = JSON.parse(response.body)
    categories = data.dig('category_list', 'categories')&.map do |c|
      { id: c['id'], name: c['name'], slug: c['slug'], topic_count: c['topic_count'].to_i }
    end || []

    render json: { categories: categories }
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # GET /api/v1/accounts/:account_id/knowledge_base/search_settings
  def search_settings
    settings = current_account.custom_attributes&.dig('kbase_search') || {}
    render json: {
      similarity_threshold: settings['similarity_threshold'] || KnowledgeBaseResponseService::DEFAULTS['similarity_threshold'],
      max_results: (settings['max_results'] || KnowledgeBaseResponseService::DEFAULTS['max_results']).to_i,
      max_context_chars: (settings['max_context_chars'] || KnowledgeBaseResponseService::DEFAULTS['max_context_chars']).to_i
    }
  end

  # PATCH /api/v1/accounts/:account_id/knowledge_base/search_settings
  def update_search_settings
    threshold = params[:similarity_threshold].to_f.clamp(0.1, 0.99)
    max_res   = params[:max_results].to_i.clamp(1, 20)
    max_chars = params[:max_context_chars].to_i.clamp(500, 10_000)

    attrs = (current_account.custom_attributes || {}).merge(
      'kbase_search' => {
        'similarity_threshold' => threshold,
        'max_results' => max_res,
        'max_context_chars' => max_chars
      }
    )
    current_account.update!(custom_attributes: attrs)

    render json: { similarity_threshold: threshold, max_results: max_res, max_context_chars: max_chars }
  end

  # POST /api/v1/accounts/:account_id/knowledge_base/search
  def search
    query = params[:query].to_s.strip
    return render json: { error: 'query requerido' }, status: :bad_request if query.blank?

    embedding = generate_embedding(query)
    return render json: { error: 'No se pudo generar el embedding' }, status: :unprocessable_entity unless embedding

    results = current_account.knowledge_items
                             .search_by_embedding(embedding, limit: params[:limit] || 5, threshold: params[:threshold] || 0.7)
                             .map do |item|
      {
        id: item.id,
        source_type: item.source_type,
        source_id: item.source_id,
        title: item.title,
        content: item.content,
        metadata: item.metadata,
        similarity: (1 - item.neighbor_distance).round(4)
      }
    end

    render json: { results: results }
  end

  # POST /api/v1/accounts/:account_id/knowledge_base/directive
  # Dispara @buscar_predefinidas sin conversación real (Daiko, n8n, etc.) — ver
  # KnowledgeBase::DirectiveRunner. `knowledge_base` no está en BOT_ACCESSIBLE_ENDPOINTS,
  # así que un token de Agent Bot recibe 401 acá (queda para una fase futura).
  def directive
    error = directive_validation_error
    return render json: { error: error[:message] }, status: error[:status] if error
    return render_openai_required if openai_api_key.blank?

    render json: directive_json(KnowledgeBase::DirectiveRunner.new(directive_context).call)
  end

  private

  def directive_validation_error
    unless params[:directive].to_s.strip.match?(SUPPORTED_DIRECTIVE)
      return { message: 'directive debe ser exactamente @buscar_predefinidas', status: :unprocessable_entity }
    end
    return { message: 'query requerido', status: :bad_request } if params[:query].to_s.strip.blank?

    nil
  end

  def directive_context
    KnowledgeBase::Context.new(
      account: current_account,
      query: params[:query].to_s.strip,
      contact_name: params[:contact_name],
      max_results: params[:limit],
      similarity_threshold: params[:threshold],
      compose: ActiveModel::Type::Boolean.new.cast(params.fetch(:compose, true))
    )
  end

  def directive_json(result)
    payload = {
      directive: '@buscar_predefinidas',
      mode: 'canned_response',
      threshold: result.threshold,
      items: result.items,
      reply: result.reply,
      source: result.source,
      model: result.model,
      resolved: result.resolved?
    }
    payload[:reason] = result.reason if result.reason.present?
    payload
  end

  # Fuentes nativas de Chatwoot que no se configuran (a diferencia de Discourse):
  # 'canned_response' (Respuestas predefinidas) y 'article' (Centro de Ayuda).
  # Siempre deben aparecer por defecto en la lista, con nombre localizado.
  def ensure_default_sources
    locale = current_account.locale.presence || I18n.default_locale
    %w[canned_response article].each do |type|
      # create_or_find_by se apoya en el índice único parcial para resolver la race
      # de dos requests concurrentes sin crear fuentes duplicadas.
      current_account.knowledge_sources.create_or_find_by(source_type: type) do |s|
        s.name   = I18n.t("knowledge_sources.names.#{type}", locale: locale)
        s.status = 'active'
      end
    end
  end

  def item_json(item)
    {
      id: item.id,
      knowledge_source_id: item.knowledge_source_id,
      source_type: item.source_type,
      source_id: item.source_id,
      title: item.title,
      content: item.content,
      metadata: item.metadata,
      created_at: item.created_at,
      updated_at: item.updated_at
    }
  end

  # Lo que tiene dentro cada fuente (sin IA), para enseñarlo junto a su «¿Qué hay aquí?».
  def source_map_by_id
    Motor2::SourceMap.new(current_account).available.to_h { |e| [e[:id], e[:auto]] }
  end

  def set_source
    @source = current_account.knowledge_sources.find(params[:id])
  end

  def source_params
    params.require(:knowledge_source).permit(:name, :source_type, :status, config: {})
  end

  def render_openai_required
    render json: {
      error: 'Configura la integración de OpenAI en la cuenta para vectorizar esta fuente.'
    }, status: :unprocessable_entity
  end

  def render_google_required
    render json: {
      error: 'Conecta tu cuenta de Google (Calendario) para leer Google Docs.'
    }, status: :unprocessable_entity
  end

  # Valida antes de crear una fuente Google Doc. Devuelve un mensaje de error o nil.
  # Fase 1 solo soporta Google Docs (texto); las Hojas de cálculo son Fase 2.
  def google_doc_precheck(config)
    url = (config || {})['file_url'].to_s
    return 'Conecta tu cuenta de Google (Calendario) para leer Google Docs.' unless google_integration

    if url.include?('/spreadsheets/')
      return 'Por ahora solo se soportan Google Docs (documentos de texto). Las Hojas de cálculo ' \
             'estarán disponibles próximamente.'
    end
    return 'Configura la integración de OpenAI en la cuenta para vectorizar esta fuente.' if openai_api_key.blank?

    nil
  end

  # Completa el config de una fuente Google Doc: extrae el file_id de la URL/ID que
  # pegó el usuario y asocia la integración Google del usuario actual.
  def build_google_doc_config(config)
    config ||= {}
    raw = config['file_url'].presence || config['file_id'].presence
    {
      'file_url' => config['file_url'],
      'file_id' => GoogleDocsService.extract_file_id(raw),
      'integration_id' => google_integration&.id
    }
  end

  def enqueue_google_doc_sync(source)
    # Primero el estado: si la tarea termina antes, no se queda «sincronizando».
    source.update(sync_status: 'syncing')
    GoogleDocSyncJob.perform_later(action: 'upsert', source_id: source.id, account_id: current_account.id)
  end

  # Valida antes de crear una fuente Google Sheet. Devuelve un mensaje de error o nil.
  def google_sheet_precheck(config)
    url = (config || {})['file_url'].to_s
    return 'Conecta tu cuenta de Google (Calendario) para leer Google Sheets.' unless google_integration
    return 'Pega la URL de una Hoja de cálculo de Google (/spreadsheets/...).' unless url.include?('/spreadsheets/')
    return 'Configura la integración de OpenAI en la cuenta para usar esta fuente.' if openai_api_key.blank?

    nil
  end

  # Completa el config de una Google Sheet: file_id, integración, modo, rango y
  # "consulta en vivo" (solo modo Datos): refresca la foto local por modifiedTime+TTL.
  def build_google_sheet_config(config)
    config ||= {}
    raw = config['file_url'].presence || config['file_id'].presence
    mode = config['sheet_mode'].to_s == 'data' ? 'data' : 'faq'
    live = mode == 'data' && ActiveModel::Type::Boolean.new.cast(config['live'])
    {
      'file_url' => config['file_url'],
      'file_id' => GoogleDocsService.extract_file_id(raw),
      'integration_id' => google_integration&.id,
      'sheet_mode' => mode,
      'sheet_range' => config['sheet_range'].presence,
      'live' => live || false,
      'live_ttl' => (config['live_ttl'].presence || 60).to_i
    }
  end

  def enqueue_google_sheet_sync(source)
    source.update(sync_status: 'syncing')
    GoogleSheetSyncJob.perform_later(action: 'upsert', source_id: source.id, account_id: current_account.id)
  end

  def google_integration
    @google_integration ||= UserCalendarIntegration.find_by(account_id: current_account.id, user_id: current_user.id) ||
                            UserCalendarIntegration.find_by(account_id: current_account.id)
  end

  def sync_canned_responses
    current_account.canned_responses.find_each do |cr|
      KnowledgeItemSyncJob.perform_later(
        action: 'upsert',
        source_type: 'canned_response',
        source_id: cr.id,
        account_id: current_account.id
      )
    end
    @source.update(last_synced_at: Time.current)
  end

  def sync_articles
    current_account.articles.find_each do |article|
      KnowledgeItemSyncJob.perform_later(
        action: 'upsert',
        source_type: 'article',
        source_id: article.id,
        account_id: current_account.id
      )
    end
    @source.update(last_synced_at: Time.current)
  end

  def generate_embedding(text)
    api_key = openai_api_key
    return unless api_key

    uri = URI('https://api.openai.com/v1/embeddings')
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true

    request = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{api_key}"
    request['Content-Type'] = 'application/json'
    request.body = { model: 'text-embedding-3-small', input: text }.to_json

    response = http.request(request)
    return unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig('data', 0, 'embedding')
  rescue StandardError => e
    Rails.logger.error "[KnowledgeBase] Error generating embedding: #{e.message}"
    nil
  end

  # Cada cuenta usa su propia integración OpenAI (sin fallback a ENV global, multi-tenant).
  def openai_api_key
    Kontrolya::AiTrial.key_for(current_account, count: false)
  end
end
