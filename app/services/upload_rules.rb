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

  # Contenido que nunca entra, diga lo que diga el nombre: programas, scripts, páginas y comprimidos.
  DANGEROUS = %r{
    x-msdownload|x-dosexec|x-executable|x-elf|x-mach-binary|x-sharedlib|x-msi|x-ms-installer|java-archive|
    x-sh\b|x-shellscript|javascript|ecmascript|x-python|x-perl|x-php|x-bat|x-msdos-program|vbscript|
    text/html|xhtml|image/svg|x-rar|vnd\.rar|x-7z|x-tar|gzip|x-bzip|vnd\.android\.package|macroenabled
  }x
  # Formatos de Office modernos y OpenDocument son un zip por dentro: el zip solo se acepta con esas extensiones.
  ZIP_BASED = %w[docx xlsx pptx odt ods].freeze

  module_function

  def max_bytes(context) = CONTEXTS.fetch(context)[:max]
  def max_mb(context) = max_bytes(context) / 1.megabyte
  def extensions(context) = CONTEXTS.fetch(context)[:extensions]
  def accept(context) = extensions(context).map { |ext| ".#{ext}" }.join(',')

  def error_for_io(io, context)
    return I18n.t('upload_rules.no_file') unless io.respond_to?(:original_filename) || io.respond_to?(:path)

    name = io.respond_to?(:original_filename) ? io.original_filename : File.basename(io.path)
    error_for(name: name, content_type: sniff(io, name), size: io.size, context: context)
  end

  def error_for(name:, content_type:, size:, context:)
    ext = extension(name)
    return I18n.t('upload_rules.too_big', mb: (size.to_f / 1.megabyte).round(1), max: max_mb(context)) if size.to_i > max_bytes(context)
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
