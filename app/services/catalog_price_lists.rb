# Migración CRM Zeus — la lista de precios predeterminada (crm_lookups price_list, las mismas de CRM Zeus). Como en Zeus,
# el precio del producto es el de esa lista: el formulario ya no tiene «Precio de venta» aparte; al guardar, el precio y
# la moneda de la lista predeterminada se copian a catalog_items.price / currency_id (lo que leen cotizaciones,
# contratos, Dali y agentes). Lo que crea productos sin listas (CSV, API, cotización) deja su renglón con sync_item!.
#
#   CatalogPriceLists.default_for(account)  la predeterminada; si no hay, «Precio de lista» (la crea o la marca)
#   CatalogPriceLists.sync_item!(item)      el renglón de la predeterminada con el precio y la moneda del producto
module CatalogPriceLists
  DEFAULT_NAME = 'Precio de lista'.freeze

  module_function

  def default_for(account)
    scope(account).active.find_by(is_default: true) || account.with_lock { scope(account).active.find_by(is_default: true) || mark_default(account) }
  end

  def sync_item!(item)
    return if item.price.nil?

    row = item.list_prices.find_or_initialize_by(price_list_id: default_for(item.account).id)
    row.account_id = item.account_id
    row.assign_attributes(price: item.price, currency_id: item.currency_id, currency: item.currency)
    row.save! if row.new_record? || row.changed?
  end

  def scope(account) = CrmLookup.where(account_id: account.id, kind: :price_list)

  def mark_default(account)
    list = scope(account).find_by('LOWER(name) = ?', DEFAULT_NAME.downcase) ||
           scope(account).new(name: DEFAULT_NAME, position: 0)
    list.update!(is_default: true, active: true)
    list
  end
end
