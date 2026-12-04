# Cotizaciones › Formatos — las hojas del PDF de Quotes::Document (settings.pages): qué va arriba y abajo de cada
# hoja, como en un reporteador (encabezado del documento, encabezado de página, pie de página, pie del documento).
# Solo cuenta con paged: true (Quotes::Pdf con wkhtmltopdf parchado); la liga y la vista previa son continuas y
# ahí el encabezado y el pie salen una vez, en su lugar.
#
#   header  first: solo en la 1ª (en el documento) · all: el bloque Encabezado arriba de cada hoja ·
#           reduced: completo en la 1ª y uno reducido (reduced_fields) de la 2ª en adelante
#   footer  end: al final del documento · last: al pie de la última hoja · all: al pie de cada hoja ·
#           page_and_end: un renglón corto (page_footer_text/fields) en cada hoja y el bloque Pie al final
#   signatures  in_place: donde esté el bloque Firmas · last: al pie de la última hoja · all: al pie de cada hoja
module Quotes::DocumentPages
  MARGIN_TOP = 14 # mm, sin encabezado por hoja (como siempre)
  MARGIN_BOTTOM = 16
  LINE_MM = 5 # una línea de texto chico en el pie, con su espacio
  SIGNATURES_MM = 14 # la línea de firma y su espacio, sin los renglones de abajo (Quotes::DocumentSignatures)
  SIGNATURE_IMAGE_MM = 16 # la imagen de la firma del cliente (56 px)
  PX_TO_MM = 0.265 # wkhtmltopdf a 96 dpi

  def paged? = @paged ? true : false
  def pages = config['pages']
  # Con el bloque Encabezado o Pie apagado no sale en ninguna hoja (el renglón corto de page_and_end y el número de
  # hoja son opciones aparte de las hojas: esos sí).
  def page_header = paged? && @format.block_on?('header') ? pages['header'] : 'first'

  def page_footer
    return 'end' unless paged?
    return 'end' if %w[all last].include?(pages['footer']) && !@format.block_on?('footer')

    pages['footer']
  end

  def page_signatures = paged? ? pages['signatures'] : 'in_place'
  def page_numbers? = paged? && pages['page_numbers'] ? true : false
  def repeat_table_header? = pages['repeat_table_header'] ? true : false
  def header_region? = %w[all reduced].include?(page_header)
  def footer_region? = page_footer != 'end' || page_numbers? || signatures_in_region?
  def signatures_in_region? = page_signatures != 'in_place' && signatures?
  def reduced_field?(key) = pages['reduced_fields'].include?(key)
  def page_footer_field?(key) = pages['page_footer_fields'].include?(key)
  def page_footer_text = fill(pages['page_footer_text'])
  def contact_line = company.values_at('phone', 'email', 'website').compact_blank.join(' · ')

  # Lo que ya no va en el cuerpo del documento porque sale arriba o abajo de las hojas.
  def in_page_regions
    [('header' if page_header == 'all'), ('footer' if %w[all last].include?(page_footer)),
     ('signatures' if page_signatures != 'in_place')].compact
  end

  # Las firmas que salen (bloque prendido y con alguna: la del vendedor si tiene vendedor, la del cliente).
  def signatures? = @format.block_on?('signatures') && (seller_signature? || client_signature?)
  def seller_signature? = option?('signatures', 'seller') && @quote.assignee.present?
  def client_signature? = option?('signatures', 'client')

  # El espacio que se aparta arriba y abajo de cada hoja (wkhtmltopdf lo necesita fijo, igual en todas).
  def margin_top_mm
    return MARGIN_TOP unless header_region?
    return MARGIN_TOP + 10 if page_header == 'reduced'

    height = pages['header_height']
    (height == 'auto' ? estimated_header_mm : height.to_i) + 8
  end

  def margin_bottom_mm
    return MARGIN_BOTTOM unless footer_region?

    [MARGIN_BOTTOM, 8 + (footer_lines * LINE_MM) + signatures_mm].max
  end

  private

  def signatures_mm
    return 0 unless signatures_in_region?

    above = signature_space_mm || (client_signature? && @quote.accepted_signature.present? ? SIGNATURE_IMAGE_MM : 0)
    SIGNATURES_MM + (signature_lines_count * LINE_MM) + above
  end

  def footer_lines
    lines = page_numbers? ? 1 : 0
    lines += text_lines(text('footer')) if %w[all last].include?(page_footer)
    lines += page_footer_lines if page_footer == 'page_and_end'
    lines
  end

  def page_footer_lines = text_lines(page_footer_text) + (pages['page_footer_fields'].any? ? 1 : 0)

  # Las líneas que ocupa un texto en el ancho de la hoja (~120 caracteres de letra chica por línea).
  def text_lines(text) = text.to_s.split("\n").sum { |line| [(line.length / 120.0).ceil, 1].max }

  # El alto del bloque Encabezado: lo más alto entre el logo, los datos de la empresa y la columna del folio.
  def estimated_header_mm
    folio = 26 + 20 + (15 * (2 + seller_rows.size))
    data = (option?('header', 'show_name') ? 20 : 0) + (15 * company_fields.excluding('legal_name').size)
    ((header_px(folio, data) + 18) * PX_TO_MM).ceil
  end

  # Logo arriba: suma; a un lado: lo más alto; ancho (mitad, dos tercios): los datos bajan a otro renglón.
  def header_px(folio, data)
    return [folio, data].max unless logo_src

    logo = logo_px
    px = logo_above? ? logo + 10 + [folio, data].max : [logo, folio, data].max
    logo_mode == :wide ? px + data : px
  end

  def logo_px
    return logo_height if logo_mode == :height

    width = logo_page_width * Quotes::Document::PAGE_WIDTH / 100
    ratio = logo_ratio
    ratio ? width / ratio : Quotes::Document::LOGO_MAX_HEIGHT[brand['logo_size']]
  end
end
