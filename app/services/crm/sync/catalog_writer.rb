# frozen_string_literal: true

# CrmZeus S1 — escribe en Wintook un renglón de catálogo leído del ERP (master2 `contpaq.js` validate + save de
# catálogos). El ERP pisa a Wintook (decisión 5). Cómo se encuentra el registro:
#   1. por la liga (`erp_id`);
#   2. si no, uno sin ligar con el mismo nombre (sin mayúsculas ni acentos) se liga;
#   3. si ese nombre ya lo tiene otro registro ligado a otro id del ERP → error (master2: «duplicado»);
#   4. si no hay, se crea.
# Los textos se recortan al largo de la columna (master2 `utils.left`).
class Crm::Sync::CatalogWriter
  SECTIONS = %w[price_lists warehouses sellers currencies customer_types ratings characteristics characteristic_values].freeze
  LOOKUP_KINDS = { 'price_lists' => :price_list, 'customer_types' => :customer_type, 'ratings' => :rating }.freeze

  def initialize(account)
    @account = account
  end

  # Devuelve el registro guardado; si no se puede, Crm::Sync::Error con el motivo (va a la bitácora).
  def write(section, row)
    raise Crm::Sync::Error, "Sección desconocida: #{section}" unless SECTIONS.include?(section)

    row = row.to_h.stringify_keys
    @context = nil # « en «COLOR»» en los mensajes de los valores
    raise Crm::Sync::Error, 'Falta el id del ERP.' if row['erp_id'].blank?
    raise Crm::Sync::Error, 'El nombre no ha sido definido.' if row['name'].blank?

    record = send("write_#{section}", row)
    record.erp_id = row['erp_id'].to_s
    save!(record)
  end

  private

  def write_price_lists(row)
    lookup(row, :price_list)
  end

  def write_customer_types(row)
    lookup(row, :customer_type)
  end

  def write_ratings(row)
    lookup(row, :rating)
  end

  def lookup(row, kind)
    record = target(@account.crm_lookups.where(kind: kind), row)
    record.assign_attributes(kind: kind, name: left(row['name'], 100))
    record
  end

  # El código del almacén es su nombre abreviado (master2: CCODIGOALMACEN → NOMBRE_ABREV).
  def write_warehouses(row)
    record = target(@account.crm_warehouses, row)
    record.assign_attributes(name: left(row['name'], 50), short_name: left(row['code'].presence || row['name'], 30))
    record
  end

  def write_sellers(row)
    record = target(@account.crm_sellers, row)
    record.name = left(row['name'], 100)
    record
  end

  # La moneda se empata primero por la clave del SAT (MXN, USD…): «Moneda nacional» del ERP es el «Peso mexicano»
  # que siembra Wintook. No cambia cuál es la local ni la predeterminada.
  def write_currencies(row)
    iso = row['iso_code'].to_s.strip.upcase.presence
    record = currency_for(row['erp_id'], iso) || target(@account.crm_currencies, row)
    record.assign_attributes(name: left(row['name'], 50), symbol: left(row['symbol'], 10).presence || record.symbol,
                             amount_in_words: left(row['amount_in_words'].to_s.upcase, 50).presence || record.amount_in_words)
    record.iso_code = iso if iso&.match?(/\A[A-Z]{3}\z/)
    record
  end

  def currency_for(erp_id, iso)
    scope = @account.crm_currencies
    scope.find_by(erp_id: erp_id) || (iso && scope.find_by(erp_id: nil, iso_code: iso))
  end

  def write_characteristics(row)
    record = target(@account.crm_characteristics, row)
    record.name = left(row['name'], 60)
    record
  end

  # Va después de su característica. Un valor nuevo se agrega al final (orden de captura, K0.3).
  def write_characteristic_values(row)
    parent = @account.crm_characteristics.find_by(erp_id: row['characteristic_erp_id'].to_s)
    raise Crm::Sync::Error, "La característica «#{row['characteristic']}» no está sincronizada." unless parent

    @context = " en «#{parent.name}»"
    record = target(parent.values, row)
    record.assign_attributes(name: left(row['name'], 20), code: left(row['code'], 3).presence)
    record.position = (parent.values.maximum(:position) || -1) + 1 if record.new_record?
    record
  end

  def target(scope, row)
    erp_id = row['erp_id'].to_s
    linked = scope.find_by(erp_id: erp_id)
    return linked if linked

    name = normalize(row['name'])
    same_name = scope.select { |item| normalize(item.name) == name }
    taken = same_name.find(&:erp_id)
    raise Crm::Sync::Error, "«#{row['name']}»#{@context} ya está ligado a otro registro del ERP (id #{taken.erp_id})." if taken

    same_name.first || scope.new
  end

  def save!(record)
    record.erp_synced_at = Time.current
    # Savepoint: un índice único violado no aborta la transacción de quien llama.
    return record if ActiveRecord::Base.transaction(requires_new: true) { record.save }

    raise Crm::Sync::Error, record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    raise Crm::Sync::Error, "Ya existe otro registro con el mismo nombre o clave#{@context}."
  end

  def normalize(value)
    I18n.transliterate(value.to_s.squish).downcase
  end

  def left(value, size)
    value.to_s.squish[0, size]
  end
end
