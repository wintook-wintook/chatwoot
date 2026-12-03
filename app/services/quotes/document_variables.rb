# Cotizaciones › Formatos — las variables de los textos ({{cliente}}, {{total_letra}}…: Quotes::Document::VARIABLES).
# Se llenan con los datos de la cotización al ver o imprimir el documento (Quotes::Document#fill).
#
#   total          el total del recuadro de Totales (con IVA y menos retenciones), «$1,953.33 MXN»
#   total_letra    el mismo total con letra, «MIL NOVECIENTOS CINCUENTA Y TRES PESOS 33/100 M.N.»
#   moneda         la clave de la moneda de la cotización, «MXN»
#   moneda_nombre  su nombre en Catálogos › Organizaciones › Monedas, «Peso mexicano» (si no está ahí, la clave)
module Quotes::DocumentVariables
  # La moneda de la cotización en el catálogo de Monedas (por su clave ISO).
  def currency_record
    return @currency_record if defined?(@currency_record)

    @currency_record = CrmCurrency.where(account_id: @quote.account_id, iso_code: @quote.currency).order(active: :desc).first
  end

  def currency_name = currency_record&.name.presence || @quote.currency

  private

  def variables
    quote_variables.merge(amount_variables)
  end

  def quote_variables
    { 'cliente' => @quote.contact&.name, 'empresa_cliente' => (@quote.organization || @quote.contact&.organization)&.name,
      'folio' => folio, 'vendedor' => seller['name'], 'vendedor_telefono' => seller['phone'], 'vendedor_correo' => seller['email'],
      'vigencia' => @quote.valid_until&.strftime('%d/%m/%Y'), 'condicion_pago' => @quote.payment_term_name,
      'empresa' => company['legal_name'] }
  end

  def amount_variables
    { 'total' => money(totals[:total]), 'total_letra' => amount_in_words, 'moneda' => @quote.currency,
      'moneda_nombre' => currency_name }
  end
end
