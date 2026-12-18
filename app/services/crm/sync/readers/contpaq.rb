# frozen_string_literal: true

# CrmZeus S1 — CONTPAQi Comercial (SQL Server). Consultas de master2 `contpaq.js#getSyncData` (catálogos), sin las
# columnas de liga que master2 agrega al ERP (aquí la liga vive en Wintook).
class Crm::Sync::Readers::Contpaq < Crm::Sync::Readers::Base
  include Crm::Sync::Readers::ContpaqArticles
  include Crm::Sync::Readers::ContpaqCustomers

  PRICE_LISTS = 10 # CNOMBRELISTA1..10 de ADMPARAMETROS (tPrices de master2)

  def company
    row = select('SELECT CGUIDEMPRESA, CRFCEMPRESA, CNOMBREEMPRESA FROM ADMPARAMETROS').first || {}
    { 'guid' => row['CGUIDEMPRESA'], 'rfc' => row['CRFCEMPRESA'], 'name' => row['CNOMBREEMPRESA'] }
  end

  # Mismo orden que master2: listas, almacenes, monedas, tipos de cliente, calificaciones, características y sus
  # valores. Los vendedores van aparte (`sellers`): no se importan, se ligan con usuarios.
  def catalogs
    [
      { key: 'price_lists', rows: price_lists },
      { key: 'warehouses', rows: warehouses },
      { key: 'currencies', rows: currencies },
      { key: 'customer_types', rows: classification_values(7) },
      { key: 'ratings', rows: classification_values(8) },
      { key: 'characteristics', rows: characteristics },
      { key: 'characteristic_values', rows: characteristic_values }
    ]
  end

  # Agentes de venta (1) y de venta-cobro (2), como master2.
  def sellers
    select('SELECT CIDAGENTE, CCODIGOAGENTE, CNOMBREAGENTE FROM ADMAGENTES WHERE CIDAGENTE > 0 AND CTIPOAGENTE IN (1, 2) ' \
           'ORDER BY CIDAGENTE')
      .map { |row| { 'erp_id' => row['CIDAGENTE'].to_s, 'code' => row['CCODIGOAGENTE'], 'name' => row['CNOMBREAGENTE'] } }
  end

  private

  # La lista N es la columna N de ADMPARAMETROS (su erp_id es el número). Los lugares sin nombre no se usan.
  def price_lists
    sql = (1..PRICE_LISTS).map { |n| "SELECT #{n} AS N, CNOMBRELISTA#{n} AS NOMBRE FROM ADMPARAMETROS" }.join(' UNION ALL ')
    select(sql).select { |row| row['NOMBRE'].present? }.sort_by { |row| row['N'] }
               .map { |row| { 'erp_id' => row['N'].to_s, 'name' => row['NOMBRE'] } }
  end

  def warehouses
    select('SELECT CIDALMACEN, CCODIGOALMACEN, CNOMBREALMACEN FROM ADMALMACENES WHERE CIDALMACEN > 0 ORDER BY CIDALMACEN')
      .map { |row| { 'erp_id' => row['CIDALMACEN'].to_s, 'code' => row['CCODIGOALMACEN'], 'name' => row['CNOMBREALMACEN'] } }
  end

  def currencies
    select('SELECT CIDMONEDA, CNOMBREMONEDA, CSIMBOLOMONEDA, CDESCRIPCIONPROTEGIDA, CCLAVESAT FROM ADMMONEDAS ORDER BY CIDMONEDA')
      .map do |row|
        { 'erp_id' => row['CIDMONEDA'].to_s, 'name' => row['CNOMBREMONEDA'], 'symbol' => row['CSIMBOLOMONEDA'],
          'amount_in_words' => row['CDESCRIPCIONPROTEGIDA'], 'iso_code' => row['CCLAVESAT'] }
      end
  end

  # Clasificación 7 = tipo de cliente, 8 = calificación (master2).
  def classification_values(classification)
    select('SELECT CIDVALORCLASIFICACION, CCODIGOVALORCLASIFICACION, CVALORCLASIFICACION FROM ADMCLASIFICACIONESVALORES ' \
           "WHERE CIDCLASIFICACION = #{Integer(classification)} ORDER BY CIDVALORCLASIFICACION")
      .map do |row|
        { 'erp_id' => row['CIDVALORCLASIFICACION'].to_s, 'code' => row['CCODIGOVALORCLASIFICACION'],
          'name' => row['CVALORCLASIFICACION'] }
      end
  end

  def characteristics
    select('SELECT CIDPADRECARACTERISTICA, CNOMBRECARACTERISTICA FROM ADMCARACTERISTICAS WHERE CIDPADRECARACTERISTICA > 0 ' \
           'ORDER BY CIDPADRECARACTERISTICA')
      .map { |row| { 'erp_id' => row['CIDPADRECARACTERISTICA'].to_s, 'name' => row['CNOMBRECARACTERISTICA'] } }
  end

  # La clave del valor es el nemónico (CNEMOCARACTERISTICA); se guardan en el orden del ERP.
  def characteristic_values
    select('SELECT V.CIDVALORCARACTERISTICA, V.CIDPADRECARACTERISTICA, V.CVALORCARACTERISTICA, V.CNEMOCARACTERISTICA, ' \
           'C.CNOMBRECARACTERISTICA FROM ADMCARACTERISTICASVALORES V INNER JOIN ADMCARACTERISTICAS C ' \
           'ON C.CIDPADRECARACTERISTICA = V.CIDPADRECARACTERISTICA WHERE C.CIDPADRECARACTERISTICA > 0 ' \
           'ORDER BY V.CIDPADRECARACTERISTICA, V.CIDVALORCARACTERISTICA')
      .map do |row|
        { 'erp_id' => row['CIDVALORCARACTERISTICA'].to_s, 'characteristic_erp_id' => row['CIDPADRECARACTERISTICA'].to_s,
          'characteristic' => row['CNOMBRECARACTERISTICA'], 'name' => row['CVALORCARACTERISTICA'],
          'code' => row['CNEMOCARACTERISTICA'] }
      end
  end
end
