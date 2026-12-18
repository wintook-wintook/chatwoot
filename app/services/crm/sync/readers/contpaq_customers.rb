# frozen_string_literal: true

# CrmZeus S3 — clientes de CONTPAQi Comercial (master2 `contpaq.js#getSyncData` 'clientes' + addOrgAddress). Como en S2,
# en dos pasos porque la liga vive en Wintook: `customer_index` (solo ids, todos) → Crm::Sync::CustomerSelection
# escoge → `customers(ids)`. Además de master2 se leen uso de CFDI (CUSOCFDI) y forma de pago SAT (CMETODOPAG), que
# Wintook sí tiene.
module Crm::Sync::Readers::ContpaqCustomers
  CUSTOMER_BATCH = 500
  SUPPLIER = 3 # CTIPOCLIENTE: 1 cliente, 2 cliente-proveedor, 3 proveedor

  # [{ 'erp_id' }] de los clientes activos (no proveedores). Con `code`, solo ese.
  def customer_index(code: nil)
    where = ['CESTATUS != 0', "CTIPOCLIENTE != #{SUPPLIER}", 'CIDCLIENTEPROVEEDOR > 0']
    where << "CCODIGOCLIENTE = #{adapter.literal(code, 'string')}" if code.present?
    select("SELECT CIDCLIENTEPROVEEDOR FROM ADMCLIENTES WHERE #{where.join(' AND ')} ORDER BY CCODIGOCLIENTE")
      .map { |row| { 'erp_id' => row['CIDCLIENTEPROVEEDOR'].to_s } }
  end

  # Los clientes completos, con sus domicilios, en el orden de `ids`. El nombre, como master2: el dato de addenda
  # (ADMDATOSADDENDA, TIPOCAT 1, NUMCAMPO 0) si lo tiene; si no, la razón social.
  def customers(ids)
    rows = ids.each_slice(CUSTOMER_BATCH).flat_map do |slice|
      list = slice.map { |id| Integer(id, 10) }.join(',')
      addresses = customer_addresses(list)
      select(customers_sql(list)).map { |row| customer_hash(row, addresses[row['CIDCLIENTEPROVEEDOR']] || []) }
    end
    rows.index_by { |row| row['erp_id'] }.values_at(*ids).compact
  end

  private

  def customers_sql(ids)
    <<~SQL.squish
      SELECT A.CIDCLIENTEPROVEEDOR, A.CCODIGOCLIENTE, A.CRAZONSOCIAL, DA.VALOR AS NOMBRE_ADDENDA, A.CRFC,
        A.CIDAGENTEVENTA, B.CNOMBREAGENTE, A.CIDMONEDA, C.CNOMBREMONEDA, A.CDIASCREDITOCLIENTE, A.CLIMITECREDITOCLIENTE,
        A.CIDVALORCLASIFCLIENTE1, D.CVALORCLASIFICACION AS TIPO_CLIENTE, A.CIDVALORCLASIFCLIENTE2,
        E.CVALORCLASIFICACION AS CALIFICACION, A.CEMAIL1, A.CUSOCFDI, A.CMETODOPAG
      FROM ADMCLIENTES A
        LEFT JOIN ADMAGENTES B ON B.CIDAGENTE = A.CIDAGENTEVENTA AND B.CTIPOAGENTE > 0
        LEFT JOIN ADMMONEDAS C ON C.CIDMONEDA = A.CIDMONEDA
        LEFT JOIN ADMCLASIFICACIONESVALORES D ON D.CIDVALORCLASIFICACION = A.CIDVALORCLASIFCLIENTE1
        LEFT JOIN ADMCLASIFICACIONESVALORES E ON E.CIDVALORCLASIFICACION = A.CIDVALORCLASIFCLIENTE2
        LEFT JOIN ADMDATOSADDENDA DA ON DA.IDCAT = A.CIDCLIENTEPROVEEDOR AND DA.TIPOCAT = 1 AND DA.NUMCAMPO = 0
      WHERE A.CIDCLIENTEPROVEEDOR IN (#{ids})
    SQL
  end

  # { CIDCLIENTEPROVEEDOR => [domicilios] }: fiscal (CTIPODIRECCION 0) primero, luego los de envío.
  def customer_addresses(ids)
    select(<<~SQL.squish).group_by { |row| row['CIDCATALOGO'] }.transform_values { |rows| rows.map { |row| address_hash(row) } }
      SELECT CIDDIRECCION, CIDCATALOGO, CTIPODIRECCION, CNOMBRECALLE, CNUMEROEXTERIOR, CNUMEROINTERIOR, CCOLONIA, CMUNICIPIO,
        CCIUDAD, CESTADO, CPAIS, CCODIGOPOSTAL, CTELEFONO1, CTELEFONO2, CEMAIL
      FROM ADMDOMICILIOS WHERE CTIPOCATALOGO = 1 AND CIDCATALOGO IN (#{ids})
      ORDER BY CIDCATALOGO, CTIPODIRECCION, CIDDIRECCION
    SQL
  end

  def customer_hash(row, addresses)
    {
      'erp_id' => row['CIDCLIENTEPROVEEDOR'].to_s, 'code' => row['CCODIGOCLIENTE'],
      'name' => row['NOMBRE_ADDENDA'].presence || row['CRAZONSOCIAL'], 'legal_name' => row['CRAZONSOCIAL'],
      'tax_id' => row['CRFC'], 'credit_days' => row['CDIASCREDITOCLIENTE'].to_i, 'credit_limit' => row['CLIMITECREDITOCLIENTE'].to_f,
      'invoice_email' => row['CEMAIL1'], 'cfdi_use' => row['CUSOCFDI'], 'sat_payment_form' => row['CMETODOPAG'],
      'addresses' => addresses
    }.merge(customer_links(row))
  end

  # Lo que se liga con catálogos ya sincronizados (o con usuarios, el vendedor): id del ERP y nombre para los avisos.
  def customer_links(row)
    {
      'seller_erp_id' => positive_id(row['CIDAGENTEVENTA']), 'seller' => row['CNOMBREAGENTE'],
      'currency_erp_id' => positive_id(row['CIDMONEDA']), 'currency' => row['CNOMBREMONEDA'],
      'customer_type_erp_id' => positive_id(row['CIDVALORCLASIFCLIENTE1']), 'customer_type' => row['TIPO_CLIENTE'],
      'rating_erp_id' => positive_id(row['CIDVALORCLASIFCLIENTE2']), 'rating' => row['CALIFICACION']
    }
  end

  def address_hash(row)
    {
      'erp_id' => row['CIDDIRECCION'].to_s, 'primary' => row['CTIPODIRECCION'].to_i.zero?, 'street' => row['CNOMBRECALLE'],
      'exterior_number' => row['CNUMEROEXTERIOR'], 'interior_number' => row['CNUMEROINTERIOR'], 'neighborhood' => row['CCOLONIA'],
      'town' => row['CMUNICIPIO'], 'city' => row['CCIUDAD'], 'state' => row['CESTADO'], 'country' => row['CPAIS'],
      'postal_code' => row['CCODIGOPOSTAL'], 'phone' => row['CTELEFONO1'], 'phone2' => row['CTELEFONO2'], 'email' => row['CEMAIL']
    }
  end

  def positive_id(value) = (value.to_s if value.to_i.positive?)
end
