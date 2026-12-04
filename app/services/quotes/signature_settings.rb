# Cotizaciones › Formatos — limpia settings.signatures: qué firmas salen (seller/client) y qué dice cada una bajo la
# línea (QuoteFormat::SELLER_SIGNATURE_FIELDS, CLIENT_SIGNATURE_NAMES, CLIENT_SIGNATURE_FIELDS); los textos propios,
# hasta 3 renglones de 120 caracteres; el espacio para firmar (SIGNATURE_SPACES). Lo que no venga queda de fábrica (QuoteFormat::DEFAULTS).
module Quotes::SignatureSettings
  module_function

  def clean(raw)
    return nil unless raw.is_a?(Hash)

    name = raw['client_name'] if QuoteFormat::CLIENT_SIGNATURE_NAMES.include?(raw['client_name'])
    space = raw['space'] if QuoteFormat::SIGNATURE_SPACES.include?(raw['space'])
    Quotes::FormatSettings.flags(raw, %w[seller client]).merge(
      'seller_fields' => Quotes::FormatSettings.pick(raw['seller_fields'], QuoteFormat::SELLER_SIGNATURE_FIELDS),
      'client_fields' => Quotes::FormatSettings.pick(raw['client_fields'], QuoteFormat::CLIENT_SIGNATURE_FIELDS),
      'client_name' => name, 'seller_text' => text(raw['seller_text']), 'client_text' => text(raw['client_text']),
      'space' => space
    ).compact
  end

  def text(value)
    return nil if value.nil?

    value.to_s.split(/\r?\n/).map(&:strip).compact_blank.first(QuoteFormat::SIGNATURE_TEXT_LINES)
         .map { |line| line.first(QuoteFormat::SIGNATURE_LINE_MAX) }.join("\n")
  end
end
