# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F2, D6).
# Copia al sistema las imágenes del foro para que el artículo no se rompa si el foro cambia o se cae.
#
#   copier = PortalForum::ImageCopier.new(forum_url, known: article.meta.dig('forum', 'images') || {})
#   copier.call(url)  → dirección de la copia (rails_blob_url) o nil (se deja la del foro)
#   copier.known      → { url del foro => url de la copia }: se guarda en el artículo para no volver a bajarla
#   copier.failed     → las que no se pudieron copiar (van al resumen como aviso)
#
# Solo baja imágenes del MISMO foro y de /uploads/ (nada de otros sitios: no se sigue cualquier dirección),
# hasta MAX_BYTES y si de verdad son imágenes. Las ligas a otros sitios se quedan como están.
class PortalForum::ImageCopier
  MAX_BYTES = 10.megabytes
  MAX_REDIRECTS = 2
  TIMEOUT = 20

  attr_reader :known, :failed

  def initialize(forum_url, known: {}, pause: 0.2, sleeper: ->(seconds) { sleep(seconds) })
    @forum = URI(forum_url.to_s.chomp('/'))
    @known = known.to_h.dup
    @failed = []
    @pause = pause
    @sleeper = sleeper
  end

  def call(url)
    return @known[url] if @known.key?(url)
    return unless forum_upload?(url)

    @sleeper.call(@pause) if @pause.positive?
    @known[url] = copy(url)
  rescue StandardError => e
    @failed << url
    Rails.logger.warn "[PortalForum::ImageCopier] #{url}: #{e.message}"
    nil
  end

  private

  def forum_upload?(url)
    uri = URI(url)
    uri.is_a?(URI::HTTPS) && uri.host == @forum.host && uri.path.start_with?('/uploads/')
  rescue URI::InvalidURIError
    false
  end

  def copy(url)
    response = fetch(URI(url))
    type = response['Content-Type'].to_s.split(';').first.to_s.strip
    raise "no es una imagen (#{type.presence || 'sin tipo'})" unless type.start_with?('image/')
    raise 'pesa más de lo permitido' if response.body.bytesize > MAX_BYTES

    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new(response.body), filename: File.basename(URI(url).path),
                                                  content_type: type)
    Rails.application.routes.url_helpers.rails_blob_url(blob)
  end

  # Discourse puede mandar las imágenes a su almacenamiento (S3/CDN): se siguen hasta 2 redirecciones https.
  def fetch(uri, redirects = 0)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
    return response if response.is_a?(Net::HTTPSuccess)
    raise "respondió #{response.code}" unless response.is_a?(Net::HTTPRedirection) && redirects < MAX_REDIRECTS

    target = URI.join(uri.to_s, response['Location'].to_s)
    raise 'redirige a una dirección sin https' unless target.is_a?(URI::HTTPS)

    fetch(target, redirects + 1)
  end
end
