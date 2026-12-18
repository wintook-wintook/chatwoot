# frozen_string_literal: true

# Reglas de archivos (2026-12-11) — qué se puede subir y de qué tamaño, en toda la plataforma.
# Lista de PERMITIDOS (no de prohibidos): lo que no está aquí no entra, aunque mañana salga una extensión peligrosa.
# Además del nombre se revisa el contenido real (content_type detectado por Marcel con los primeros bytes): un .exe
# renombrado a factura.pdf se rechaza.
#
#   contextos   :chat      conversaciones (lo que manda el equipo y lo que llega del cliente): documentos, imágenes,
#                          audio y video, hasta 16 MB (el tope de video de WhatsApp)
#               :document  expediente y portal (van al Drive de la empresa): documentos e imágenes, hasta 10 MB
#               :field     evidencias de campo (bitácora, reportes, tareas del portal, pagos, vencimientos):
#                          documentos, imágenes y video, hasta 10 MB
#
#   UploadRules.error_for_io(params[:file], :document)          → nil o el motivo («No se permite .exe»)
#   UploadRules.error_for(name:, content_type:, size:, context:) → igual, con lo ya detectado (un blob)
#   UploadRules.accept(:document)                               → ".pdf,.doc,…" para el <input accept>
#
# Tope de conversaciones por cuenta (2026-12-16): accounts.limits['chat_file_mb'] (Súper Administrador, junto al
# almacenamiento); vacío = 16 MB, de 1 a 100. El canal manda si su tope es menor (CHANNEL_CAPS: lo que aceptan
# WhatsApp, el correo y el SMS); solo a lo que el equipo manda al cliente, no a las notas privadas ni a lo que llega.
#   UploadRules.max_bytes(:chat, account)                         → el tope de esa cuenta
#   UploadRules.error_for(..., context: :chat, account:, channel: 'whatsapp')
module UploadRules
  DOCUMENTS = %w[pdf doc docx xls xlsx csv ppt pptx txt odt ods].freeze
  IMAGES = %w[jpg jpeg png webp heic heif gif].freeze
  AUDIO = %w[ogg oga opus mp3 m4a aac amr wav].freeze
  VIDEO = %w[mp4 3gp mov webm].freeze

  CONTEXTS = {
    chat: { extensions: DOCUMENTS + IMAGES + AUDIO + VIDEO, max: 16.megabytes },
    document: { extensions: DOCUMENTS + IMAGES, max: 10.megabytes },
    field: { extensions: DOCUMENTS + IMAGES + VIDEO, max: 10.megabytes }
  }.freeze

  CHAT_DEFAULT_MB = 16
  CHAT_MAX_MB = 100
  # MB que acepta cada canal según el tipo de archivo (WhatsApp de Meta; correo: Gmail/Outlook ~25 MB; SMS de Twilio).
  CHANNEL_CAPS = {
    'whatsapp' => { image: 5, audio: 16, video: 16, document: 100 },
    'email' => { image: 25, audio: 25, video: 25, document: 25 },
    'sms' => { image: 5, audio: 5, video: 5, document: 5 }
  }.freeze

  # Contenido que nunca entra, diga lo que diga el nombre: programas, scripts, páginas y comprimidos.
  DANGEROUS = %r{
    x-msdownload|x-dosexec|x-executable|x-elf|x-mach-binary|x-sharedlib|x-msi|x-ms-installer|java-archive|
    x-sh\b|x-shellscript|javascript|ecmascript|x-python|x-perl|x-php|x-bat|x-msdos-program|vbscript|
    text/html|xhtml|image/svg|x-rar|vnd\.rar|x-7z|x-tar|gzip|x-bzip|vnd\.android\.package|macroenabled
  }x
  # Formatos de Office modernos y OpenDocument son un zip por dentro: el zip solo se acepta con esas extensiones.
  ZIP_BASED = %w[docx xlsx pptx odt ods].freeze

  module_function

  def max_bytes(context, account = nil)
    return chat_max_mb(account).megabytes if context == :chat && account

    CONTEXTS.fetch(context)[:max]
  end

  def max_mb(context, account = nil) = max_bytes(context, account) / 1.megabyte

  # El tope por archivo en las conversaciones de la cuenta (Súper Administrador); vacío = 16, de 1 a 100.
  def chat_max_mb(account)
    value = account&.limits.is_a?(Hash) ? account.limits['chat_file_mb'] : nil
    mb = value.presence&.to_i || CHAT_DEFAULT_MB
    mb.clamp(1, CHAT_MAX_MB)
  end

  # El canal por el que sale (para su tope): whatsapp, email, sms o nil (web, internas: solo el de la cuenta).
  def channel_kind(inbox)
    case inbox&.channel_type
    when 'Channel::Whatsapp' then 'whatsapp'
    when 'Channel::Email' then 'email'
    when 'Channel::TwilioSms' then inbox.channel.try(:medium).to_s == 'whatsapp' ? 'whatsapp' : 'sms'
    end
  end

  def media_kind(ext)
    return :image if IMAGES.include?(ext)
    return :audio if AUDIO.include?(ext)
    return :video if VIDEO.include?(ext)

    :document
  end

  # [MB que acepta el canal para ese archivo, tipo] o nil.
  def channel_cap(channel, ext)
    caps = CHANNEL_CAPS[channel.to_s]
    caps && [caps[media_kind(ext)], media_kind(ext)]
  end

  def extensions(context) = CONTEXTS.fetch(context)[:extensions]
  def accept(context) = extensions(context).map { |ext| ".#{ext}" }.join(',')

  def error_for_io(io, context)
    return I18n.t('upload_rules.no_file') unless io.respond_to?(:original_filename) || io.respond_to?(:path)

    name = io.respond_to?(:original_filename) ? io.original_filename : File.basename(io.path)
    error_for(name: name, content_type: sniff(io, name), size: io.size, context: context)
  end

  # opts: account (su tope de conversaciones), channel (whatsapp, email, sms: el tope del canal)
  def error_for(name:, content_type:, size:, context:, **opts)
    account = opts[:account]
    channel = opts[:channel]
    ext = extension(name)
    mb = (size.to_f / 1.megabyte).round(1)
    return I18n.t('upload_rules.too_big', mb: mb, max: max_mb(context, account)) if size.to_i > max_bytes(context, account)

    cap, kind = channel_cap(channel, ext)
    if cap && size.to_i > cap.megabytes
      return I18n.t('upload_rules.channel_too_big', channel: I18n.t("upload_rules.channels.#{channel}"),
                                                    kind: I18n.t("upload_rules.kinds.#{kind}"), max: cap, mb: mb)
    end
    return I18n.t('upload_rules.type', ext: ext.presence || '?') unless extensions(context).include?(ext)
    return I18n.t('upload_rules.content', ext: ext) unless content_ok?(ext, content_type.to_s)

    nil
  end

  # Para lo que llega del cliente: por qué no se guarda (tipo o tamaño), o nil si se guarda.
  def blocked?(name:, content_type:, size:, context: :chat) = error_for(name: name, content_type: content_type, size: size, context: context)

  def extension(name) = File.extname(name.to_s).delete('.').downcase

  def content_ok?(ext, type)
    return false if type.match?(DANGEROUS)
    return ZIP_BASED.include?(ext) if type == 'application/zip'

    true
  end

  # El tipo real por los primeros bytes (y el nombre solo para afinar: un zip con nombre .docx es docx).
  def sniff(io, name)
    io.rewind if io.respond_to?(:rewind)
    type = Marcel::MimeType.for(io.respond_to?(:tempfile) ? io.tempfile : io, name: name)
    io.rewind if io.respond_to?(:rewind)
    type
  rescue StandardError
    'application/octet-stream'
  end
end
