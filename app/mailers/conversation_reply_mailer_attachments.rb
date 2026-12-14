# frozen_string_literal: true

# Los archivos de los mensajes van DENTRO del correo (antes solo salía «attachment [click here to view]»), hasta 10 MB en
# total por correo. Lo que pase del tope (o no se pueda bajar) queda como liga. Dos formas:
#   attach_message_files   los archivos del mensaje: las imágenes a la vista abajo del texto (inline, cid:) y los demás como
#                          adjuntos. Con content_attributes.plain_files (campañas: TrackingCampaigns::EmailFiles), todos
#                          llegan solo como adjuntos.
#   inline_body_images     las imágenes que van en el texto de un correo de campaña, en su lugar y con su ancho.
# Lo usan ConversationReplyMailer (email_reply y reply_without_summary) y Motor2CampaignMailer; las plantillas leen
# @attached_files: { attachment_id => { inline: 'cid:…', width: } | { name: } }.
module ConversationReplyMailerAttachments
  MAX_ATTACHMENTS_BYTES = 10.megabytes
  INLINE_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  # 2026-12-08 — ancho máximo de la imagen a la vista: con solo max-width 100 % un flyer de 1200 px llenaba todo el
  # correo. Las más chicas se quedan en su tamaño (sin estirarse).
  INLINE_MAX_WIDTH = 480
  BLOB_PATH = %r{/rails/active_storage/blobs/(?:redirect/|proxy/)?([^/?]+)/}

  private

  def attach_message_files(messages)
    @attached_files = {}
    Array(messages).each do |message|
      message.attachments.to_a.each { |attachment| attach_message_file(attachment, visible: !plain_files?(message)) }
    end
  end

  def attach_message_file(attachment, visible:)
    blob = attachment.file.attached? ? attachment.file.blob : nil
    return if blob.nil? || blob.byte_size > attachment_budget

    @attached_files[attachment.id] = attach_blob(blob, visible: visible)
  rescue StandardError => e
    Rails.logger.warn "[ConversationReplyMailer] adjunto #{attachment.id} queda como liga: #{e.class}: #{e.message}"
  end

  def plain_files?(message) = message.content_attributes.to_h.with_indifferent_access[:plain_files].present?

  def attachment_budget = @attachment_budget ||= MAX_ATTACHMENTS_BYTES

  def attach_blob(blob, visible: true)
    name = unique_attachment_name(blob.filename.to_s.presence || 'archivo')
    file = { mime_type: blob.content_type, content: blob.download }
    @attachment_budget = attachment_budget - blob.byte_size
    unless visible && INLINE_TYPES.include?(blob.content_type)
      attachments[name] = file
      return { name: name }
    end

    attachments.inline[name] = file
    { inline: attachments[name].url, name: name, width: inline_width(blob) }
  end

  def inline_width(blob, most = INLINE_MAX_WIDTH)
    width = blob.metadata.to_h['width'].to_i
    width.positive? ? [width, most].min : most
  end

  def unique_attachment_name(name)
    return name unless attachments[name]

    base = File.basename(name, '.*')
    ext = File.extname(name)
    (2..).lazy.map { |n| "#{base}-#{n}#{ext}" }.find { |candidate| attachments[candidate].nil? }
  end

  # Las imágenes guardadas aquí que van en el texto → dentro del correo. Si no cabe, se queda con su dirección.
  def inline_body_images(html)
    fragment = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    done = {}
    fragment.css('img').each { |img| inline_image(img, done) }
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end

  def inline_image(img, done)
    blob = body_blob(img['src'].to_s)
    return unless blob

    size_image(img, inline_width(blob, (img['src'][/[?&]w=(\d+)/, 1] || INLINE_MAX_WIDTH).to_i))
    done[blob.id] ||= blob.byte_size <= attachment_budget && attach_blob(blob)[:inline]
    img['src'] = done[blob.id] || img['src']
  rescue StandardError => e
    Rails.logger.warn "[ConversationReplyMailer] imagen del texto queda con su dirección: #{e.class}: #{e.message}"
  end

  def body_blob(src)
    signed_id = src[BLOB_PATH, 1]
    signed_id && ActiveStorage::Blob.find_signed(CGI.unescape(signed_id))
  end

  def size_image(img, width)
    img['alt'] = img['title'].to_s
    img.remove_attribute('title')
    img['width'] = width.to_s
    img['style'] = "display: block; width: #{width}px; max-width: 100%; height: auto; border: 0;"
  end
end
