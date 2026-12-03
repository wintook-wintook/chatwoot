# Migración CRM Zeus — lo que llega y sale del producto además de sus campos: los componentes del kit y los precios por
# lista (se reemplazan los que hay) y su JSON. Lo usa Api::V1::Accounts::CatalogItemsController.
#
#   CatalogItems::ZeusParts.save(item, params[:catalog_item])  → true / false (si algo falla no se guarda nada)
#   CatalogItems::ZeusParts.json(item)                          → { 'status', 'components', 'prices', … }
module CatalogItems::ZeusParts
  FIELDS = %i[status suspended_on suspension_reason is_stockable is_kit purchase_unit purchase_unit_content unit_weight
              notes currency_id].freeze

  module_function

  def save(item, raw)
    take_default_price(item, raw)
    CatalogItem.transaction do
      raise ActiveRecord::Rollback unless item.save && sync_components(item, raw) && sync_prices(item, raw)

      CatalogPriceLists.sync_item!(item)
      true
    end || false
  end

  # Como en CRM Zeus, el precio del producto es el de la lista predeterminada: el que llega en ese renglón (y su moneda).
  def take_default_price(item, raw)
    default_id = CatalogPriceLists.default_for(item.account).id
    row = Array(raw[:prices]).find { |r| r[:price_list_id].to_i == default_id && r[:price].present? }
    return unless row

    item.price = row[:price]
    item.currency_id = row[:currency_id] if row[:currency_id].present?
  end

  # Si no es kit, sin componentes; si es kit y llegan `components`, esos.
  def sync_components(item, raw)
    return item.kit_components.destroy_all && true unless item.is_kit?
    return true unless raw.key?(:components)

    item.kit_components.destroy_all
    Array(raw[:components]).each_with_index.all? do |row, index|
      part = item.kit_components.create(row.permit(:component_id, :quantity, :replaceable, :units_editable).merge(position: index))
      part.persisted? || copy_errors(item, part, :components)
    end
  end

  # Los precios por lista que llegan (sin precio = usa el de venta).
  def sync_prices(item, raw)
    return true unless raw.key?(:prices)

    item.list_prices.destroy_all
    Array(raw[:prices]).all? do |row|
      next true if row[:price].blank?

      price = item.list_prices.create(row.permit(:price_list_id, :price, :currency_id))
      price.persisted? || copy_errors(item, price, :prices)
    end
  end

  def copy_errors(item, record, field)
    record.errors.full_messages.each { |message| item.errors.add(field, message) }
    false
  end

  def json(item)
    item.attributes.slice(*FIELDS.map(&:to_s)).merge(
      'status_label' => item.status_label, 'catalog_status' => item.catalog_status, 'sellable' => item.sellable?,
      'purchase_unit_content' => item.purchase_unit_content.to_f, 'unit_weight' => item.unit_weight.to_f,
      'extra_tax_rate_ids' => item.extra_tax_rate_ids, 'extra_taxes' => item.quote_extra_taxes,
      'components' => item.quote_components, 'prices' => prices(item)
    )
  end

  def prices(item)
    item.list_prices.includes(:price_list).map do |row|
      { price_list_id: row.price_list_id, price_list_name: row.price_list.name, price: row.price.to_f, currency: row.currency,
        currency_id: (row.currency_id unless row.currency_id == item.currency_id), # vacío = la del producto
        quote_price: item.quote_unit_price(row.price).to_f }
    end
  end
end
