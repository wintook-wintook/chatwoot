# Cotizaciones › Formatos — limpia las opciones de las hojas del PDF (settings.pages, Quotes::DocumentPages) antes de
# guardarlas: solo modos y campos conocidos. Lo que no venga se queda con lo de fábrica (QuoteFormat::DEFAULTS['pages']).
module Quotes::PageSettings
  BOOL = ActiveModel::Type::Boolean.new

  module_function

  def clean(raw)
    return nil unless raw.is_a?(Hash)

    { 'header' => choice(raw['header'], QuoteFormat::PAGE_HEADERS), 'footer' => choice(raw['footer'], QuoteFormat::PAGE_FOOTERS),
      'signatures' => choice(raw['signatures'], QuoteFormat::PAGE_SIGNATURES),
      'page_numbers' => flag(raw['page_numbers']), 'repeat_table_header' => flag(raw['repeat_table_header']),
      'header_height' => choice(raw['header_height'].to_s, QuoteFormat::HEADER_HEIGHTS),
      'reduced_fields' => Quotes::FormatSettings.pick(raw['reduced_fields'], QuoteFormat::REDUCED_FIELDS),
      'page_footer_fields' => Quotes::FormatSettings.pick(raw['page_footer_fields'], QuoteFormat::PAGE_FOOTER_FIELDS),
      'page_footer_text' => (raw['page_footer_text'].to_s.strip.first(300) unless raw['page_footer_text'].nil?) }.compact
  end

  def choice(value, allowed) = (value if allowed.include?(value))
  def flag(value) = (BOOL.cast(value) unless value.nil?)
end
