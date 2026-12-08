# frozen_string_literal: true

# Los archivos de los mensajes van DENTRO del correo (antes solo salía «attachment [click here to view]»): las imágenes
# a la vista en el cuerpo (inline, cid:) y los demás como adjuntos, hasta 10 MB en total por correo. Lo que pase del
# tope (o no se pueda bajar) queda como liga. Lo usa ConversationReplyMailer (email_reply y reply_without_summary); las
# plantillas leen @attached_files: { attachment_id => { inline: 'cid:…', width: } | { name: } }.
module ConversationReplyMailerAttachments
  MAX_ATTACHMENTS_BYTES = 10.megabytes
  INLINE_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  # 2026-12-08 — ancho máximo de la imagen a la vista: con solo max-width 100 % un flyer de 1200 px llenaba todo el
  # correo. Las más chicas se quedan en su tamaño (sin estirarse).
  INLINE_MAX_WIDTH = 480

  private

  def attach_message_files(messages)
    @attached_files = {}
    budget = MAX_ATTACHMENTS_BYTES
    Array(messages).flat_map { |message| message.attachments.to_a }.each do |attachment|
      blob = attachment.file.attached? ? attachment.file.blob : nil
      next if blob.nil? || blob.byte_size > budget

      @attached_files[attachment.id] = attach_blob(blob)
      budget -= blob.byte_size
    rescue StandardError => e
      Rails.logger.warn "[ConversationReplyMailer] adjunto #{attachment.id} queda como liga: #{e.class}: #{e.message}"
    end
  end

  def attach_blob(blob)
    name = unique_attachment_name(blob.filename.to_s.presence || 'archivo')
    file = { mime_type: blob.content_type, content: blob.download }
    unless INLINE_TYPES.include?(blob.content_type)
      attachments[name] = file
      return { name: name }
    end

    attachments.inline[name] = file
    { inline: attachments[name].url, name: name, width: inline_width(blob) }
  end

  def inline_width(blob)
    width = blob.metadata.to_h['width'].to_i
    width.positive? ? [width, INLINE_MAX_WIDTH].min : INLINE_MAX_WIDTH
  end

  def unique_attachment_name(name)
    return name unless attachments[name]

    base = File.basename(name, '.*')
    ext = File.extname(name)
    (2..).lazy.map { |n| "#{base}-#{n}#{ext}" }.find { |candidate| attachments[candidate].nil? }
  end
end
