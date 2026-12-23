# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F2).
# Pasa el HTML ya armado de un mensaje de Discourse (`cooked`) a markdown de artículo.
#
#   PortalForum::ArticleContent.new(cooked, forum_url:, link_for:, image_for:).markdown
#
#   link_for.(topic_id, slug) → dirección del artículo importado de ese tema, o nil (se deja la liga al foro).
#                        `slug` llega solo si la liga es de OTRO dominio: el importador debe exigir que sea el
#                        mismo slug del tema (así se reconoce el dominio anterior del foro y no un foro ajeno).
#   image_for.(url)      → dirección de la copia en el sistema (D6), o nil (se deja la del foro)
#
# Lo propio de Discourse que se arregla antes de convertir:
#   - imágenes en «lightbox» → solo la imagen ORIGINAL (no la reducida, ni el nombre y tamaño que pinta el foro)
#   - direcciones «//foro…» o «/uploads…» → completas con https
#   - anclas de los títulos, iconos (svg), emojis en imagen y menciones (@usuario) → fuera / texto
#   - tarjetas de otros temas o sitios (onebox) y videos → una liga
#   - citas (aside.quote) → cita de markdown; «details» → título en negritas y su contenido
#   - ligas a temas del foro (también desde su dominio anterior: mismo /t/<slug>/<id>) → al artículo importado
class PortalForum::ArticleContent
  TOPIC_PATH = %r{\A/t/(?:([^/]+)/)?(\d+)(?:/\d+)?/?\z}
  YOUTUBE = 'https://www.youtube.com/watch?v=%s'.freeze

  def initialize(cooked, forum_url:, link_for: ->(_id, _slug) {}, image_for: ->(_url) {})
    @cooked = cooked.to_s
    @forum = URI(forum_url.to_s.chomp('/'))
    @link_for = link_for
    @image_for = image_for
  end

  def markdown
    @markdown ||= begin
      fragment = Nokogiri::HTML::DocumentFragment.parse(@cooked)
      clean!(fragment)
      text = ReverseMarkdown.convert(fragment.to_html, unknown_tags: :bypass, github_flavored: true)
      # El salto forzado (<br>) sale como «dos espacios + fin de renglón»; se deja como «\» para que no se pierda
      # al quitar los espacios sobrantes (el Centro de ayuda muestra el salto simple como espacio).
      text.gsub(/[ \t]{2,}\n(?=[^\n])/, "\\\n").gsub(/[ \t]+$/, '').gsub(/\n{3,}/, "\n\n").strip
    end
  end

  # Las imágenes del foro que trae el mensaje (originales, con dirección completa).
  def image_urls
    fragment = Nokogiri::HTML::DocumentFragment.parse(@cooked)
    lightboxes = fragment.css('a.lightbox').filter_map { |a| absolute(a['href']) }
    images = fragment.css('img').reject { |img| emoji?(img) || img.ancestors('a.lightbox').any? }.filter_map { |img| absolute(img['src']) }
    (lightboxes + images).uniq.select { |url| forum_upload?(url) }
  end

  def forum_upload?(url)
    uri = URI(url)
    uri.host == @forum.host && uri.path.start_with?('/uploads/')
  rescue URI::InvalidURIError
    false
  end

  private

  # En orden: primero las imágenes en «lightbox» (traen su propio <img>), al final las ligas que quedaron.
  CLEANUP = [
    ['div.lightbox-wrapper', :replace_lightbox],
    ['img', :fix_image],
    ['aside.onebox, div.onebox', :replace_onebox],
    ['.lazy-video-container, .lazyYT, iframe', :replace_video],
    ['aside.quote', :replace_quote],
    ['details', :replace_details],
    ['a.mention, a.mention-group', :replace_mention],
    ['a[href]', :fix_link]
  ].freeze

  def clean!(fragment)
    fragment.css('svg, div.meta, a.anchor, .badge-wrapper').each(&:remove)
    CLEANUP.each { |selector, step| fragment.css(selector).each { |node| send(step, node) } }
    soften_line_breaks(fragment)
  end

  # Un salto de línea dentro del texto (fuera de código) es un espacio en HTML; el convertidor lo descarta y
  # pegaría la palabra con la liga siguiente («y[Paso 2]»).
  def soften_line_breaks(fragment)
    fragment.xpath('.//text()[not(ancestor::pre) and not(ancestor::code)]').each do |text|
      text.content = text.content.gsub(/[ \t]*\n[ \t]*/, ' ') if text.content.include?("\n") && text.content.strip.present?
      # Tras un <br> el renglón empieza ahí: sin el espacio que dejaba el salto de línea.
      text.content = text.content.lstrip if text.previous_sibling&.name == 'br'
    end
  end

  def replace_mention(mention) = mention.replace(mention.text)

  def replace_lightbox(box)
    link = box.at_css('a.lightbox')
    img = box.at_css('img')
    return box.remove if img.nil?

    original = absolute(link && link['href']) || absolute(img['src'])
    box.replace(image_node(box, original, img['alt']))
  end

  def fix_image(img)
    return if img['data-forum-done']
    return img.remove if emoji?(img)

    img.replace(image_node(img, absolute(img['src']), img['alt']))
  end

  def image_node(context, url, alt)
    node = Nokogiri::XML::Node.new('img', context.document)
    node['src'] = (url && @image_for.call(url)) || url.to_s
    node['alt'] = alt.to_s.strip == 'image' ? '' : alt.to_s.strip
    node['data-forum-done'] = '1' # ya revisada: el paso de <img> no la vuelve a copiar
    node
  end

  def emoji?(img) = img['class'].to_s.split.include?('emoji')

  def replace_onebox(box)
    href = box['data-onebox-src'].presence || box.at_css('header a, h3 a, a')&.[]('href')
    title = box.at_css('h3, h4, .onebox-body h3')&.text.to_s.squish.presence || href
    return box.remove if href.blank?

    box.replace(paragraph_link(box, href, title))
  end

  def replace_video(video)
    id = video['data-video-id'].presence || video['data-youtube-id'].presence
    href = id ? format(YOUTUBE, id) : video['src']
    return video.remove if href.blank?

    video.replace(paragraph_link(video, href, video['data-video-title'].presence || href))
  end

  def paragraph_link(context, href, title)
    paragraph = Nokogiri::XML::Node.new('p', context.document)
    link = Nokogiri::XML::Node.new('a', context.document)
    link['href'] = href
    link.content = title
    paragraph.add_child(link)
    paragraph
  end

  def replace_quote(quote)
    quote.at_css('.title')&.remove
    blockquote = quote.at_css('blockquote') || quote
    node = Nokogiri::XML::Node.new('blockquote', quote.document)
    node.inner_html = blockquote.inner_html
    quote.replace(node)
  end

  def replace_details(details)
    summary = details.at_css('summary')
    title = summary&.text.to_s.squish
    summary&.remove
    details.replace("#{"<p><strong>#{CGI.escapeHTML(title)}</strong></p>" if title.present?}#{details.inner_html}")
  end

  def fix_link(link)
    href = absolute(link['href'])
    return if href.nil?

    link['href'] = topic_link(href) || href
  end

  # Liga a un tema del foro: de este dominio, o de otro con el mismo /t/<slug>/<id> (el dominio anterior).
  def topic_link(href)
    uri = URI(href)
    match = uri.path.to_s.match(TOPIC_PATH)
    return if match.nil?

    same_host = uri.host == @forum.host
    return if !same_host && match[1].blank?

    @link_for.call(match[2].to_i, same_host ? nil : match[1])
  rescue URI::InvalidURIError
    nil
  end

  def absolute(url)
    url = url.to_s.strip
    return if url.blank? || url.start_with?('#', 'mailto:', 'tel:')
    return "https:#{url}" if url.start_with?('//')
    return "#{@forum.scheme}://#{@forum.host}#{url}" if url.start_with?('/')

    url
  end
end
