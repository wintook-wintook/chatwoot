# frozen_string_literal: true

# CrmZeus S2 — escribe en catalog_items un artículo leído del ERP (master2 `contpaq.js` validate + save 'articulos').
# El ERP pisa a Wintook. Cómo se encuentra el producto:
#   1. por la liga (`erp_id`);
#   2. si no, por la clave (`sku`), sin importar mayúsculas;
#   3. si no, uno sin liga y sin clave que se llame igual;
#   4. si no hay, se crea.
# Precios, impuestos, características y componentes van con el producto: o se guarda todo o nada. Lo que el ERP no
# tiene (categoría, foto, costo, estatus, precios de listas sin liga) no se toca; la descripción y la clave SAT vacías
# en el ERP tampoco borran las de Wintook.
class Crm::Sync::ArticleWriter
  def initialize(account, user = nil)
    @account = account
    @user = user
  end

  # Devuelve los avisos ([] si no hay); si no se puede guardar, Crm::Sync::Error con el motivo.
  def write(row)
    @row = row.to_h.deep_stringify_keys
    @notes = []
    check_row!
    ActiveRecord::Base.transaction(requires_new: true) { save_item! }
    @notes
  rescue ActiveRecord::RecordInvalid => e
    raise Crm::Sync::Error, e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    raise Crm::Sync::Error, 'Ya existe otro producto con el mismo nombre o clave.'
  end

  private

  attr_reader :row

  def check_row!
    raise Crm::Sync::Error, 'Falta el id del ERP.' if row['erp_id'].blank?
    raise Crm::Sync::Error, 'El nombre del artículo no ha sido definido.' if row['name'].blank?
    raise Crm::Sync::Error, 'La clave del artículo no ha sido definida.' if row['code'].blank?
  end

  def save_item!
    CatalogParameters.ensure!(@account)
    item = find_item
    item.assign_attributes(basics(item))
    item.assign_attributes(stock_fields(item))
    item.assign_attributes(Crm::Sync::ArticleTaxes.new(@account).attributes(row))
    reactivate(item)
    assign_price(item)
    assign_characteristics(item)
    item.save!
    save_prices(item)
    save_components(item)
  end

  # Solo si la baja la puso la sincronización (ArticleRetirement): la que alguien hizo a mano se respeta.
  def reactivate(item)
    return unless item.status_inactive? && item.suspension_reason == Crm::Sync::ArticleRetirement::REASON

    item.status = :active
    @notes << 'reactivado: volvió a estar activo en el ERP'
  end

  def find_item
    items = @account.catalog_items
    items.find_by(erp_id: row['erp_id'].to_s) || by_code(items) ||
      items.where(erp_id: nil, sku: nil).find_by('LOWER(name) = ?', clean_name.downcase) ||
      items.new(price: 0, created_by: @user)
  end

  def by_code(items)
    found = items.where('LOWER(sku) = ?', code.downcase).order(Arel.sql('erp_id NULLS FIRST')).first
    return unless found
    raise Crm::Sync::Error, "La clave #{code} ya está ligada a otro artículo del ERP (id #{found.erp_id})." if found.erp_id
    # master2: «ya se encuentra registrada como artículo no catalogado».
    raise Crm::Sync::Error, "La clave #{code} ya la tiene un producto no catalogado." if found.uncatalogued?

    found
  end

  def basics(item)
    { erp_id: row['erp_id'].to_s, erp_synced_at: Time.current, updated_by: @user, sku: code, name: name_for(item),
      description: row['description'].presence || item.description }
  end

  def stock_fields(item)
    { is_kit: row['kit'] == true, is_stockable: row['stockable'] == true, unit_weight: row['weight'].to_s.to_d,
      sat_code: row['sat_code'].presence || item.sat_code, catalog_unit: unit_for(row['unit'], row['unit_sat_code']),
      purchase_unit: row['purchase_unit'].to_s.squish.first(20) }
  end

  def code = row['code'].to_s.squish.first(30)
  def clean_name = row['name'].to_s.squish.first(200)

  # El ERP deja repetir nombres y Wintook no: el segundo lleva su clave para distinguirlo.
  def name_for(item)
    others = @account.catalog_items.where.not(id: item.id)
    return clean_name unless others.exists?(['LOWER(name) = ?', clean_name.downcase])

    name = "#{clean_name.first(165)} (#{code})"
    @notes << "el nombre ya existe en el catálogo; quedó como «#{name}»"
    name
  end

  def unit_for(name, sat_code)
    unit = CatalogParameters.unit_for(@account, name)
    unit.update!(sat_code: sat_code) if unit && sat_code.present? && unit.sat_code != sat_code.to_s.strip.upcase
    unit
  end

  # El precio del producto es el de la lista predeterminada (CatalogPriceLists). Si esa lista no es del ERP, se queda
  # el que tenía, con su moneda.
  def assign_price(item)
    list = CatalogPriceLists.default_for(@account)
    return if list.erp_id.nil? && item.persisted?

    price = prices.find { |entry| entry['erp_id'] == list.erp_id }
    currency = currency_for(price)
    item.price = price ? price['price'].to_s.to_d : 0
    item.crm_currency = currency if currency
  end

  def prices = Array(row['prices'])

  # La del artículo; sin ella, la de la lista.
  def currency_for(price)
    erp_id = row['currency_erp_id'].presence || price&.dig('currency_erp_id')
    return if erp_id.blank? || erp_id.to_s == '0'

    @account.crm_currencies.find_by(erp_id: erp_id.to_s) ||
      raise(Crm::Sync::Error, "La moneda #{row['currency'] || "de la lista «#{price['name']}»"} no ha sido sincronizada.")
  end

  # Quedan los del ERP (mayores que cero); se quitan los demás de listas ligadas. El de la predeterminada lo pone el
  # producto al guardarse.
  def save_prices(item)
    default_id = CatalogPriceLists.default_for(@account).id
    lists = @account.crm_lookups.price_list.where.not(erp_id: nil).pluck(:erp_id, :id).to_h
    wanted = wanted_prices(lists)
    item.list_prices.where(price_list_id: lists.values - wanted.keys - [default_id]).destroy_all
    wanted.except(default_id).each { |list_id, entry| save_price(item, list_id, entry) }
  end

  def save_price(item, list_id, entry)
    price = CatalogItemPrice.find_or_initialize_by(catalog_item_id: item.id, price_list_id: list_id)
    price.update!(price: entry['price'].to_s.to_d, crm_currency: currency_for(entry) || item.crm_currency)
  end

  # { price_list_id => renglón del ERP }
  def wanted_prices(lists)
    prices.to_h do |entry|
      id = lists[entry['erp_id'].to_s] || raise(Crm::Sync::Error, "La lista de precios «#{entry['name']}» no ha sido sincronizada.")
      [id, entry]
    end
  end

  # Con cotizaciones no se cambian (CatalogItemCharacteristics): se avisa y se sincroniza lo demás.
  def assign_characteristics(item)
    ids = characteristic_ids
    wanted = { uses_characteristics: ids.any?, characteristic1_id: ids[0], characteristic2_id: ids[1], characteristic3_id: ids[2] }
    return if wanted.all? { |field, value| item[field] == value }
    return item.assign_attributes(wanted) unless item.in_quotes?

    @notes << 'sus características no se cambiaron porque ya está en cotizaciones'
  end

  def characteristic_ids
    Array(row['characteristics']).map do |entry|
      @account.crm_characteristics.find_by(erp_id: entry['erp_id'].to_s)&.id ||
        raise(Crm::Sync::Error, "La característica «#{entry['name']}» no ha sido sincronizada.")
    end.uniq
  end

  # Los componentes que ya estaban conservan «Reemplazable» y «Unidades editables», que el ERP no tiene.
  def save_components(item)
    wanted = item.is_kit? ? wanted_components : {}
    raise Crm::Sync::Error, 'No se encontraron componentes registrados.' if item.is_kit? && wanted.empty?

    item.kit_components.where.not(component_id: wanted.keys).destroy_all
    wanted.each_with_index do |(component_id, quantity), position|
      CatalogItemComponent.find_or_initialize_by(kit_id: item.id, component_id: component_id).update!(quantity: quantity, position: position)
    end
  end

  # { component_id => cantidad }. El ERP repite el componente si lleva varias características: se suman.
  def wanted_components
    Array(row['components']).each_with_object({}) do |entry, wanted|
      component = @account.catalog_items.find_by(erp_id: entry['erp_id'].to_s)
      raise Crm::Sync::Error, "El componente «#{entry['erp_id']} - #{entry['name']}» no ha sido sincronizado." unless component

      wanted[component.id] = (wanted[component.id] || 0) + entry['quantity'].to_s.to_d
    end
  end
end
