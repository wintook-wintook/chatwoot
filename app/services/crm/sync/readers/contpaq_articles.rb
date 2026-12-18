# frozen_string_literal: true

# CrmZeus S2 — artículos de CONTPAQi Comercial (master2 `contpaq.js#getSyncData` 'articulos'). En dos pasos, porque la
# liga vive en Wintook: `article_index` (solo ids, todos) → Crm::Sync::ArticleSelection escoge → `articles(ids)`.
module Crm::Sync::Readers::ContpaqArticles
  BATCH = 500 # ids por consulta
  TAXES = 3 # CIMPUESTO1..3
  WITHHOLDINGS = 2 # CRETENCION1..2
  CLASSIFICATION = 25 # Clasificación 1 del producto
  KIT = 2 # CTIPOPRODUCTO: 1 producto, 2 paquete, 3 servicio

  # El filtro por la Clasificación 1, con el nombre que le puso la empresa.
  def article_classification
    name = select("SELECT CNOMBRECLASIFICACION FROM ADMCLASIFICACIONES WHERE CIDCLASIFICACION = #{CLASSIFICATION}").first
    { 'name' => name && name['CNOMBRECLASIFICACION'],
      'values' => classification_values(CLASSIFICATION).map { |row| row.slice('erp_id', 'name') } }
  end

  # [{ 'erp_id', 'kit' }] de los activos. Con `code`, solo ese artículo.
  def article_index(code: nil, classification_id: nil)
    where = ['CSTATUSPRODUCTO != 0', 'CIDPRODUCTO > 0']
    where << "CCODIGOPRODUCTO = #{adapter.literal(code, 'string')}" if code.present?
    where << "CIDVALORCLASIFICACION1 = #{Integer(classification_id, 10)}" if classification_id.present?
    select("SELECT CIDPRODUCTO, CTIPOPRODUCTO FROM ADMPRODUCTOS WHERE #{where.join(' AND ')} ORDER BY CCODIGOPRODUCTO")
      .map { |row| { 'erp_id' => row['CIDPRODUCTO'].to_s, 'kit' => row['CTIPOPRODUCTO'] == KIT } }
  end

  # Los artículos completos, en el orden de `ids`.
  def articles(ids)
    lists = article_price_lists
    rows = ids.each_slice(BATCH).flat_map do |slice|
      list = slice.map { |id| Integer(id, 10) }.join(',')
      components = article_components(list)
      select(articles_sql(list)).map { |row| article_hash(row, lists, components[row['CIDPRODUCTO']] || []) }
    end
    rows.index_by { |row| row['erp_id'] }.values_at(*ids).compact
  end

  private

  def articles_sql(ids)
    numbers = { 'CPRECIO' => self.class::PRICE_LISTS, 'CIMPUESTO' => TAXES, 'CRETENCION' => WITHHOLDINGS, 'CIDPADRECARACTERISTICA' => 3 }
              .flat_map { |field, count| (1..count).map { |n| "A.#{field}#{n}" } }
    <<~SQL.squish
      SELECT A.CIDPRODUCTO, A.CCODIGOPRODUCTO, A.CNOMBREPRODUCTO, A.CDESCRIPCIONPRODUCTO, A.CTIPOPRODUCTO, A.CPESOPRODUCTO,
        A.CCLAVESAT, A.CBANCARACTERISTICAS, A.CESEXENTO, A.CIDMONEDA, D.CNOMBREMONEDA, #{numbers.join(', ')},
        B.CNOMBREUNIDAD AS UNIDAD_VENTA, B.CCLAVESAT AS SAT_VENTA, B.CCLAVEINT AS INT_VENTA, C.CNOMBREUNIDAD AS UNIDAD_COMPRA,
        AC1.CNOMBRECARACTERISTICA AS CARACTERISTICA1, AC2.CNOMBRECARACTERISTICA AS CARACTERISTICA2,
        AC3.CNOMBRECARACTERISTICA AS CARACTERISTICA3
      FROM ADMPRODUCTOS A
        LEFT JOIN ADMUNIDADESMEDIDAPESO B ON B.CIDUNIDAD = #{unit_id('CIDUNIDADVENTA')}
        LEFT JOIN ADMUNIDADESMEDIDAPESO C ON C.CIDUNIDAD = #{unit_id('CIDUNIDADCOMPRA')}
        LEFT JOIN ADMMONEDAS D ON D.CIDMONEDA = A.CIDMONEDA
        LEFT JOIN ADMCARACTERISTICAS AC1 ON AC1.CIDPADRECARACTERISTICA = A.CIDPADRECARACTERISTICA1
        LEFT JOIN ADMCARACTERISTICAS AC2 ON AC2.CIDPADRECARACTERISTICA = A.CIDPADRECARACTERISTICA2
        LEFT JOIN ADMCARACTERISTICAS AC3 ON AC3.CIDPADRECARACTERISTICA = A.CIDPADRECARACTERISTICA3
      WHERE A.CIDPRODUCTO IN (#{ids})
    SQL
  end

  # La unidad de venta (o de compra); sin ella, la base.
  def unit_id(field)
    "CASE WHEN A.#{field} > 0 THEN A.#{field} WHEN A.CIDUNIDADBASE > 0 THEN A.CIDUNIDADBASE ELSE -1 END"
  end

  def article_hash(row, lists, components)
    {
      'erp_id' => row['CIDPRODUCTO'].to_s, 'code' => row['CCODIGOPRODUCTO'], 'name' => row['CNOMBREPRODUCTO'],
      'description' => row['CDESCRIPCIONPRODUCTO'], 'stockable' => row['CTIPOPRODUCTO'] == 1, 'kit' => row['CTIPOPRODUCTO'] == KIT,
      'weight' => row['CPESOPRODUCTO'], 'sat_code' => row['CCLAVESAT'], 'unit' => row['UNIDAD_VENTA'],
      'unit_sat_code' => row['SAT_VENTA'].presence || row['INT_VENTA'], 'purchase_unit' => row['UNIDAD_COMPRA'],
      'currency_erp_id' => (row['CIDMONEDA'].to_s if row['CIDMONEDA'].to_i.positive?), 'currency' => row['CNOMBREMONEDA'],
      'prices' => article_prices(row, lists), 'exempt' => row['CESEXENTO'] == 1, 'taxes' => article_taxes(row),
      'withholdings' => positives(row, 'CRETENCION', WITHHOLDINGS), 'characteristics' => article_characteristics(row),
      'components' => components
    }
  end

  # «Exento» es del impuesto 1 (el IVA): su porcentaje no cuenta; el 2 y el 3 siguen.
  def article_taxes(row)
    positives(row['CESEXENTO'] == 1 ? row.merge('CIMPUESTO1' => 0) : row, 'CIMPUESTO', TAXES)
  end

  def positives(row, field, count)
    (1..count).filter_map { |n| row["#{field}#{n}"] if row["#{field}#{n}"].to_f.positive? }
  end

  # Solo los precios mayores que cero, con el nombre de su lista y la moneda de ella (la usa el artículo sin moneda).
  def article_prices(row, lists)
    lists.filter_map do |list|
      price = row["CPRECIO#{list['erp_id']}"]
      list.merge('price' => price) if price.to_f.positive?
    end
  end

  def article_characteristics(row)
    return [] unless row['CBANCARACTERISTICAS'] == 1

    (1..3).filter_map do |n|
      id = row["CIDPADRECARACTERISTICA#{n}"].to_i
      { 'erp_id' => id.to_s, 'name' => row["CARACTERISTICA#{n}"] } if id.positive?
    end
  end

  def article_price_lists
    sql = (1..self.class::PRICE_LISTS).map do |n|
      "SELECT #{n} AS N, CNOMBRELISTA#{n} AS NOMBRE, CIDMONEDALISTA#{n} AS MONEDA FROM ADMPARAMETROS"
    end
    select(sql.join(' UNION ALL ')).sort_by { |row| row['N'] }
                                   .map { |row| { 'erp_id' => row['N'].to_s, 'name' => row['NOMBRE'], 'currency_erp_id' => row['MONEDA'].to_s } }
  end

  # { CIDPAQUETE => [{ 'erp_id', 'name', 'quantity' }] }
  def article_components(ids)
    select('SELECT K.CIDPAQUETE, K.CIDPRODUCTO, K.CCANTIDADPRODUCTO, P.CNOMBREPRODUCTO FROM ADMCOMPONENTESPAQUETE K ' \
           "INNER JOIN ADMPRODUCTOS P ON P.CIDPRODUCTO = K.CIDPRODUCTO WHERE K.CIDPAQUETE IN (#{ids}) ORDER BY K.CIDCOMPONENTE")
      .group_by { |row| row['CIDPAQUETE'] }
      .transform_values do |rows|
        rows.map { |row| { 'erp_id' => row['CIDPRODUCTO'].to_s, 'name' => row['CNOMBREPRODUCTO'], 'quantity' => row['CCANTIDADPRODUCTO'] } }
      end
  end
end
