# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0/F1).
# Lee un foro Discourse por su API, solo lectura. Sin llave ve lo público; con llave (y su usuario), también lo
# privado (D10). En F0 solo trae las categorías para «Probar conexión»; F1 agrega temas y temas sueltos.
class PortalForum::Client
  class Error < StandardError; end

  TIMEOUT = 15

  def self.for(portal) = new(portal.forum['url'], api_key: portal.forum_api_key, api_username: portal.forum['api_username'])

  def initialize(url, api_key: nil, api_username: nil)
    @url = url.to_s.strip.chomp('/')
    @api_key = api_key.presence
    @api_username = api_username.presence || 'system'
  end

  # [{ id:, name:, slug:, topic_count:, private:, parent_id: }] con las subcategorías aplanadas.
  def categories
    list = get('/categories.json', include_subcategories: true).dig('category_list', 'categories')
    raise Error, 'el foro no regresó categorías' unless list.is_a?(Array)

    list.flat_map { |category| [category_json(category), *Array(category['subcategory_list']).map { |sub| category_json(sub, category['id']) }] }
  end

  private

  def category_json(category, parent_id = nil)
    { id: category['id'], name: category['name'].to_s, slug: category['slug'].to_s, topic_count: category['topic_count'].to_i,
      private: category['read_restricted'] == true, parent_id: parent_id }
  end

  def get(path, query = {})
    uri = URI("#{@url}#{path}")
    raise Error, 'la dirección del foro debe empezar con https://' unless uri.is_a?(URI::HTTPS)

    uri.query = URI.encode_www_form(query) if query.any?
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request_for(uri))
    end
    raise Error, error_for(response) unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue JSON::ParserError
    raise Error, 'la dirección no regresó datos de un foro Discourse'
  rescue Error
    raise
  rescue StandardError => e
    raise Error, "no se pudo conectar con el foro (#{e.class.name.demodulize})"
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
