# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0/F1).
# Lee un foro Discourse por su API, solo lectura. Sin llave ve lo público; con llave (y su usuario), también lo
# privado (D10).
#   categories      las categorías (F0, «Probar conexión»), con el tema «Acerca de…» de cada una
#   topics(cat)     los temas de una categoría, página por página, sin su «Acerca de…» (F1)
#   topic(id)       un tema con su primer mensaje en HTML (F1); NotFound si ya no está (borrado u oculto, D8)
# Sin llave Discourse deja ≈ 60 peticiones por minuto: entre una y otra se espera PAUSE y, si el foro pide
# esperar (429), se respeta su Retry-After hasta RETRIES veces.
class PortalForum::Client
  class Error < StandardError; end
  class NotFound < Error; end

  TIMEOUT = 15
  PAUSE = 1.0 # segundos entre peticiones
  RETRIES = 3
  MAX_WAIT = 60
  MAX_PAGES = 200 # 6,000 temas por categoría: tope contra un foro que nunca dice «ya no hay más»

  def self.for(portal, **) = new(portal.forum['url'], api_key: portal.forum_api_key, api_username: portal.forum['api_username'], **)

  def initialize(url, api_key: nil, api_username: nil, pause: PAUSE, sleeper: ->(seconds) { sleep(seconds) })
    @url = url.to_s.strip.chomp('/')
    @api_key = api_key.presence
    @api_username = api_username.presence || 'system'
    @pause = pause
    @sleeper = sleeper
    @requested = false
  end

  # [{ id:, name:, slug:, topic_count:, private:, parent_id: }] con las subcategorías aplanadas.
  def categories
    list = get('/categories.json', include_subcategories: true).dig('category_list', 'categories')
    raise Error, 'el foro no regresó categorías' unless list.is_a?(Array)

    list.flat_map { |category| [category_json(category), *Array(category['subcategory_list']).map { |sub| category_json(sub, category['id']) }] }
  end

  # Recorre los temas de una categoría ({ id:, slug:, about_topic_id: } como la regresa `categories`).
  # Cada tema: { id:, title:, slug:, category_id:, created_at:, visible: }. Solo los de esa categoría (no los de
  # sus subcategorías: cada subcategoría se palomea aparte).
  def topics(category)
    return enum_for(:topics, category) unless block_given?

    MAX_PAGES.times do |page|
      list = get("/c/#{category[:slug]}/#{category[:id]}.json", page: page, no_subcategories: true)['topic_list'].to_h
      Array(list['topics']).each do |topic|
        next if topic['id'] == category[:about_topic_id] || topic['category_id'] != category[:id]

        yield topic_summary(topic)
      end
      break if list['more_topics_url'].blank?
    end
  end

  # { id:, title:, slug:, category_id:, tags:, visible:, created_at:, url:,
  #   post: { id:, version:, updated_at:, cooked:, username:, name: } }
  def topic(id)
    data = get("/t/#{id.to_i}.json")
    post = Array(data.dig('post_stream', 'posts')).find { |p| p['post_number'] == 1 }
    raise NotFound, "el tema #{id} no tiene su primer mensaje" if post.nil? || post['hidden'] || post['deleted_at']

    topic_summary(data).merge(tags: tag_names(data['tags']), post: post_json(post))
  end

  private

  def category_json(category, parent_id = nil)
    { id: category['id'], name: category['name'].to_s, slug: category['slug'].to_s, topic_count: category['topic_count'].to_i,
      private: category['read_restricted'] == true, parent_id: parent_id,
      about_topic_id: category['topic_url'].to_s[%r{/(\d+)\z}, 1]&.to_i }
  end

  def topic_summary(topic)
    { id: topic['id'], title: topic['title'].to_s, slug: topic['slug'].to_s, category_id: topic['category_id'],
      created_at: topic['created_at'], visible: topic['visible'] != false, url: "#{@url}/t/#{topic['slug']}/#{topic['id']}" }
  end

  def post_json(post)
    { id: post['id'], version: post['version'].to_i, updated_at: post['updated_at'], cooked: post['cooked'].to_s,
      username: post['username'], name: post['name'] }
  end

  # Discourse regresa las etiquetas como textos o, en versiones nuevas, como { name: … }.
  def tag_names(tags) = Array(tags).filter_map { |tag| tag.is_a?(Hash) ? tag['name'] : tag }.map(&:to_s)

  def get(path, query = {})
    uri = URI("#{@url}#{path}")
    raise Error, 'la dirección del foro debe empezar con https://' unless uri.is_a?(URI::HTTPS)

    uri.query = URI.encode_www_form(query) if query.any?
    response = request_with_retries(uri)
    raise NotFound, "no se encontró #{path}" if response.code.to_i == 404 && path.start_with?('/t/')
    raise Error, error_for(response) unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue JSON::ParserError
    raise Error, 'la dirección no regresó datos de un foro Discourse'
  rescue Error
    raise
  rescue StandardError => e
    raise Error, "no se pudo conectar con el foro (#{e.class.name.demodulize})"
  end

  def request_with_retries(uri)
    attempts = 0
    loop do
      @sleeper.call(@pause) if @requested && @pause.positive?
      @requested = true
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        http.request(request_for(uri))
      end
      return response unless response.code.to_i == 429 && (attempts += 1) <= RETRIES

      @sleeper.call(response['Retry-After'].to_i.clamp(1, MAX_WAIT))
    end
  end

  def request_for(uri)
    request = Net::HTTP::Get.new(uri)
    request['Accept'] = 'application/json'
    if @api_key
      request['Api-Key'] = @api_key
      request['Api-Username'] = @api_username
    end
    request
  end

  def error_for(response)
    case response.code.to_i
    when 401, 403 then 'el foro rechazó la llave o el usuario'
    when 404 then 'no se encontró un foro Discourse en esa dirección'
    when 429 then 'el foro pidió esperar (demasiadas peticiones); intenta en un momento'
    else "el foro respondió con error #{response.code}"
    end
  end
end
