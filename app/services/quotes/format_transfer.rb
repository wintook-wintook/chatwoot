# Cotizaciones › Formatos — exportar un formato a un archivo (.json) e importarlo en otra cuenta (o en otro servidor).
# El diseño no apunta a nada propio de la cuenta (ni catálogos ni usuarios: las variables se llenan con la cotización),
# así que se lleva tal cual. Opcional: el logo propio del formato (dentro del archivo, en base64) y los datos de la
# empresa que se cambian solo en ese formato (header.company: suelen ser de la empresa de origen).
#
#   data = Quotes::FormatTransfer.export(format, settings: lo_de_pantalla, name:, logo: true, company: false)
#   format = Quotes::FormatTransfer.import!(account, texto_del_archivo)   # Quotes::FormatTransfer::Error si no sirve
#
# Al importar siempre se crea un formato nuevo (nunca el de por omisión ni encima de otro) y pasa por las mismas
# validaciones del diseñador (Quotes::FormatSettings.clean, fórmulas, logo PNG/JPG/WEBP de hasta 2 MB). Lo que el
# archivo no traiga toma el valor de fábrica y lo que no se conozca se ignora: sirve con archivos de otra versión.
module Quotes::FormatTransfer
  Error = Class.new(StandardError)

  KIND = 'kontrolya.quote_format'.freeze
  VERSION = 1
  FILE_MAX = 4.megabytes
  LOGO_MAX = 2.megabytes

  module_function

  def export(format, settings: nil, name: nil, logo: true, company: false)
    settings = Quotes::FormatSettings.clean((settings || format.settings).to_h)
    settings['header']&.delete('company') unless company
    data = { 'kind' => KIND, 'version' => VERSION, 'exported_at' => Time.current.iso8601,
             'name' => name.to_s.squish.presence || format.name, 'settings' => settings }
    data['logo'] = logo_data(format.logo) if logo && format.logo.attached?
    data
  end

  def filename(data) = "formato-#{data['name'].to_s.parameterize.presence || 'cotizacion'}.json"

  def import!(account, text)
    data = parse(text)
    format = account.quote_formats.new(name: free_name(account, data['name']), settings: data['settings'], is_default: false)
    attach_logo(format, data['logo']) if data['logo'].present?
    raise Error, format.errors.full_messages.join(', ') unless format.save

    format
  end

  def parse(text)
    raise Error, I18n.t('quote_formats.import.too_big') if text.to_s.bytesize > FILE_MAX

    data = JSON.parse(text.to_s)
    raise Error, I18n.t('quote_formats.import.invalid') unless data.is_a?(Hash) && data['kind'] == KIND && data['settings'].is_a?(Hash)

    data
  rescue JSON::ParserError
    raise Error, I18n.t('quote_formats.import.invalid')
  end

  def logo_data(attachment)
    blob = attachment.blob
    { 'filename' => blob.filename.to_s, 'content_type' => blob.content_type, 'data' => Base64.strict_encode64(blob.download) }
  end

  def attach_logo(format, raw)
    bytes = Base64.strict_decode64(raw['data'].to_s) if raw.is_a?(Hash)
    raise Error, I18n.t('quote_formats.errors.logo') if bytes.blank? || bytes.bytesize > LOGO_MAX

    format.logo.attach(io: StringIO.new(bytes), filename: raw['filename'].to_s.presence || 'logo',
                       content_type: raw['content_type'].to_s)
  rescue ArgumentError
    raise Error, I18n.t('quote_formats.errors.logo')
  end

  # El del archivo o, si ya hay uno así, «… (importado)», «… (importado 2)»…
  def free_name(account, name)
    base = name.to_s.squish.presence || I18n.t('quote_formats.import.default_name')
    taken = account.quote_formats.pluck(:name).map(&:downcase)
    suffix = I18n.t('quote_formats.import.suffix')
    candidates = [base, "#{base} (#{suffix})"] + (2..50).map { |n| "#{base} (#{suffix} #{n})" }
    candidates.map { |c| c.first(80) }.find { |c| taken.exclude?(c.downcase) } || base.first(80)
  end
end
