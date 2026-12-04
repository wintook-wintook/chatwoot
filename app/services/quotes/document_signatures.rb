# Cotizaciones › Formatos — lo que dice cada firma bajo su línea (settings.signatures, Quotes::Document). Por omisión,
# como siempre: el vendedor con su nombre y la empresa; el cliente con «Firma de aceptación».
#
#   vendedor  seller_fields (name, phone, email, company) en ese orden y seller_text (hasta 3 renglones, con variables)
#   cliente   client_name: acceptance («Firma de aceptación») · contact · organization · both (contacto y empresa);
#             client_fields (tax_id, phone, email) y client_text. Si ya aceptó en línea, el nombre que escribió al
#             firmar va en lugar del principal (es lo que firmó), y abajo «Aceptada el …».
# Cada renglón es [texto, principal?]: el principal en letra normal, los demás chicos y en gris. Los datos que no
# hay (un vendedor sin celular, un cliente sin RFC) no salen.
module Quotes::DocumentSignatures
  def seller_signature_lines
    values = { 'name' => @quote.assignee&.name, 'phone' => seller['phone'], 'email' => seller['email'],
               'company' => company['legal_name'] }
    lines = signature('seller_fields').filter_map { |key| values[key].presence }
    with_main(lines) + custom_lines('seller_text')
  end

  def client_signature_lines
    contact = @quote.contact
    fields = { 'tax_id' => client_organization&.tax_id, 'phone' => contact&.phone_number, 'email' => contact&.email }
    extra = signature('client_fields').filter_map { |key| fields[key].presence } + [accepted_on].compact
    with_main(client_name_lines) + extra.map { |text| [text, false] } + custom_lines('client_text')
  end

  # Los mm para firmar arriba de las líneas (nil = normal, como siempre: sin espacio extra salvo la firma en línea).
  def signature_space_mm = QuoteFormat::SIGNATURE_SPACE_MM[config.dig('signatures', 'space')]

  # El mayor número de renglones bajo la línea de las firmas que salen (para el espacio al pie de las hojas).
  def signature_lines_count
    [(seller_signature_lines.size if seller_signature?), (client_signature_lines.size if client_signature?)].compact.max || 0
  end

  private

  def signature(key) = config.dig('signatures', key)

  def client_organization = @quote.organization || @quote.contact&.organization

  def accepted_on
    I18n.t('quote_formats.accepted_on', date: @quote.decided_at.strftime('%d/%m/%Y')) if @quote.won? && @quote.decided_at
  end

  # El nombre principal: el que escribió al aceptar en línea o el que pide el formato (sin datos: «Firma de aceptación»).
  def client_name_lines
    return [@quote.accepted_by_name] if @quote.accepted_by_name.present?

    contact = @quote.contact&.name
    organization = client_organization&.name
    names = { 'contact' => [contact], 'organization' => [organization.presence || contact],
              'both' => [contact, organization].uniq }.fetch(signature('client_name'), [])
    names.compact_blank.presence || [I18n.t('quote_formats.client_signature')]
  end

  def with_main(lines) = lines.each_with_index.map { |text, index| [text, index.zero?] }

  def custom_lines(key) = fill(signature(key).to_s).split("\n").compact_blank.map { |text| [text, false] }
end
