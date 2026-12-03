# Migración CRM Zeus — lo que la partida de una cotización tomó del artículo de Zeus:
#
#   Quotes::CatalogExtras.clean_components(raw)          → [{ catalog_item_id, name, sku, unit, per_kit, quantity,
#                                                             replaceable, units_editable }] (el kit desglosado, sin precio)
#   Quotes::CatalogExtras.uncatalogued_item(account, attrs, user)
#        «por catalogar»: la partida libre con «Dar de alta en el catálogo» crea el producto con su precio e impuesto,
#        marcado por catalogar para que alguien lo revise. Si ya hay uno con ese nombre, regresa ese.
module Quotes::CatalogExtras
  COMPONENT_KEYS = %w[catalog_item_id name sku unit per_kit quantity replaceable units_editable].freeze
  MAX_COMPONENTS = 100

  module_function

  def clean_components(raw)
    Array(raw).first(MAX_COMPONENTS).filter_map do |row|
      row = row.to_h.stringify_keys.slice(*COMPONENT_KEYS)
      component(row) if row['name'].present? && row['quantity'].to_d.positive?
    end
  end

  def component(row)
    row.merge('catalog_item_id' => row['catalog_item_id'].presence&.to_i, 'name' => row['name'].to_s.squish.first(200),
              'quantity' => row['quantity'].to_d.round(5).to_f, 'per_kit' => row['per_kit'].presence&.to_d&.to_f,
              'replaceable' => flag(row['replaceable']), 'units_editable' => flag(row['units_editable']))
  end

  def flag(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  def uncatalogued_item(account, attrs, user)
    name = attrs[:description].to_s.squish.first(200)
    return if name.blank?

    account.catalog_items.find_by('LOWER(name) = ?', name.downcase) || create_uncatalogued(account, name, attrs, user)
  end

  def create_uncatalogued(account, name, attrs, user)
    item = account.catalog_items.create(
      name: name, kind: CatalogItem.kind_from(attrs[:kind]) || 'product', unit: attrs[:unit], price: attrs[:unit_price].to_d,
      tax_rate_id: account.tax_rates.transfer.where(id: attrs[:tax_rate_id]).pick(:id),
      catalog_status: :uncatalogued, cataloged_at: nil, created_by: user
    )
    item if item.persisted?
  end
end
