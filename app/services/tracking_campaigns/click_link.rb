# frozen_string_literal: true

# Campaña con Vendedor IA — las ligas de los correos pasan por /c/:token para contar quién dio clic (los
# líderes dejaron de medir aperturas: los lectores de correo las abren solos). Public::CampaignClicksController lo
# registra y redirige.
#
#   - Una liga suelta sale como liga con texto: [zoom.us/meeting/register/…](…/c/…) o el nombre que le puso la empresa
#     en la ficha (brief links). Las imágenes ![alt](url) no se tocan (no son clic) ni las ligas de la plataforma
#     (baja, encuesta: ya empiezan con FRONTEND_URL).
#   - Token corto y firmado «<seguimiento base 36>-<firma de 10>-<liga>»: la liga es «L<n>» (la n de las ligas de la
#     ficha) o la dirección en base64url. La firma (HMAC con secret_key_base) cubre seguimiento + dirección: no se
#     puede alterar. read también lee los tokens largos de antes (MessageVerifier).
module TrackingCampaigns::ClickLink
  MARKDOWN = %r{(?<!!)\[([^\]]+)\]\((https?://[^\s)]+)\)}
  BARE = %r{(?<![(\[/])\bhttps?://[^\s<>)\]]+}
  TRAILING = /[.,;:!?]+\z/
  TOKEN = /\A([0-9a-z]+)-(\h{10})-([A-Za-z0-9_-]+)\z/
  LABEL_MAX = 50

  module_function

  def wrap(text, tracking)
    return text if host.blank?

    links = brief_links(tracking)
    linked = text.gsub(MARKDOWN) do |whole|
      label = Regexp.last_match(1)
      url = Regexp.last_match(2)
      url.start_with?(host) ? whole : "[#{label}](#{tracked(url, tracking, links)})"
    end
    linked.gsub(BARE) { |url| bare(url, tracking, links) }
  end

  # Una dirección suelta → [texto](liga contada); el punto o la coma del final se quedan fuera.
  def bare(match, tracking, links)
    url = match.sub(TRAILING, '')
    rest = match[url.length..]
    return match if url.start_with?(host)

    "[#{label(url, links)}](#{tracked(url, tracking, links)})#{rest}"
  end

  def tracked(url, tracking, links = brief_links(tracking))
    index = links.index { |link| link['url'] == url }
    ref = index ? "L#{index}" : Base64.urlsafe_encode64(url, padding: false)
    "#{host}/c/#{tracking.id.to_s(36)}-#{digest(tracking.id, url)}-#{ref}"
  end

  # [tracking_id, url] o nil si el token no es válido.
  def read(token)
    match = TOKEN.match(token.to_s)
    return verifier.verified(token.to_s) unless match

    tracking_id = match[1].to_i(36)
    url = ref_url(tracking_id, match[3])
    return nil unless url && ActiveSupport::SecurityUtils.secure_compare(match[2], digest(tracking_id, url))

    [tracking_id, url]
  rescue ArgumentError
    nil
  end

  def ref_url(tracking_id, ref)
    index = ref[/\AL(\d+)\z/, 1]
    return Base64.urlsafe_decode64(ref).force_encoding(Encoding::UTF_8) unless index

    brief_links(ContactTracking.find_by(id: tracking_id))[index.to_i]&.dig('url')
  end

  # El texto de la liga: el nombre de la ficha (si no es el «Liga» de fábrica) o dominio + ruta corta.
  def label(url, links)
    name = links.find { |link| link['url'] == url }&.dig('name').to_s.delete('[]').strip
    return name if name.present? && name != 'Liga'

    short_label(url)
  end

  def short_label(url)
    uri = URI.parse(url)
    parts = uri.path.to_s.split('/').compact_blank
    text = [uri.host.to_s.delete_prefix('www.'), *parts.first(2)].join('/')
    text += '/…' if parts.size > 2 || uri.query.present?
    text.length > LABEL_MAX ? "#{text.first(LABEL_MAX - 1)}…" : text
  rescue URI::InvalidURIError
    url.sub(%r{\Ahttps?://(www\.)?}, '').first(LABEL_MAX)
  end

  def brief_links(tracking)
    Array(tracking&.tracking_campaign&.brief.to_h['links']).select { |link| link.is_a?(Hash) && link['url'].present? }
  end

  def digest(tracking_id, url)
    OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "campaign_click:#{tracking_id}|#{url}").first(10)
  end

  def verifier = Rails.application.message_verifier(:campaign_click)

  def host = ENV.fetch('FRONTEND_URL', '').chomp('/')
end
