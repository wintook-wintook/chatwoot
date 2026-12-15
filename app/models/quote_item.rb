# == Schema Information
#
# Table name: quote_items
#
#  id                :bigint           not null, primary key
#  accepted          :boolean
#  components        :jsonb            not null
#  description       :string           not null
#  discount_percent  :decimal(5, 2)    default(0.0), not null
#  extra_taxes       :jsonb            not null
#  kind              :integer
#  position          :integer          default(0), not null
#  quantity          :decimal(12, 2)   default(1.0), not null
#  source_currency   :string(3)
#  source_unit_price :decimal(14, 2)
#  tax_percent       :decimal(5, 2)    default(0.0), not null
#  total             :decimal(14, 2)   default(0.0), not null
#  unit              :string
#  unit_cost         :decimal(14, 2)
#  unit_price        :decimal(14, 2)   default(0.0), not null
#  withholdings      :jsonb            not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  catalog_item_id   :bigint
#  quote_id          :bigint           not null
#  tax_rate_id       :bigint
#
# Indexes
#
#  index_quote_items_on_account_id       (account_id)
#  index_quote_items_on_catalog_item_id  (catalog_item_id)
#  index_quote_items_on_quote_id         (quote_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (catalog_item_id => catalog_items.id) ON DELETE => nullify
#  fk_rails_...  (quote_id => quotes.id) ON DELETE => cascade
#

# Plan-Catalogo-Cotizaciones V1 — partida de una cotización: del catálogo o libre.
# total = cantidad × precio − descuento (%) + impuesto (%).
class QuoteItem < ApplicationRecord
  belongs_to :account
  belongs_to :quote, inverse_of: :items
  belongs_to :catalog_item, optional: true

  enum kind: { product: 0, service: 1, part: 2 }

  before_validation -> { self.withholdings = Quotes::Withholdings.clean(withholdings) }
  # Migración CRM Zeus: impuestos adicionales (IEPS…) y, si es kit, sus componentes desglosados (sin precio).
  before_validation -> { self.extra_taxes = Quotes::Withholdings.clean(extra_taxes) }
  before_validation -> { self.components = Quotes::CatalogExtras.clean_components(components) }
  before_validation :compute_total
  # Tablero de control (BI0, 2026-12-11): el costo del catálogo al cotizar, para la utilidad por venta, cliente y producto.
  # Se toma al ligar el producto (o al cambiarlo); si la partida viene en otra moneda se convierte con el mismo tipo de
  # cambio que su precio (unit_price / source_unit_price).
  before_save :take_unit_cost, if: -> { catalog_item_id.present? && (unit_cost.nil? || will_save_change_to_catalog_item_id?) }

  validates :description, presence: true, length: { maximum: 500 }
  validates :quantity, numericality: { greater_than: 0 }
  validates :unit_price, numericality: { greater_than_or_equal_to: 0 }
  validates :discount_percent, :tax_percent, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }

  def net_amount
    (quantity.to_d * unit_price.to_d * (1 - (discount_percent.to_d / 100))).round(2)
  end

  # Con el precio del Catálogo que ya incluye el impuesto (CatalogItem#price_includes_tax), la partida suma exacto ese
  # precio: el impuesto es lo que falta para llegar a él (si no, 2 × $350 salía $699.99 por redondear el precio sin IVA).
  def tax_amount
    included = included_gross
    return (included - net_amount).round(2) if included

    (net_amount * all_tax_percent / 100).round(2)
  end

  # El % principal más los adicionales, todos sobre el importe neto (como en Zeus).
  def all_tax_percent = tax_percent.to_d + Array(extra_taxes).sum { |tax| tax['percent'].to_d }

  # El precio con impuesto de la partida, si viene tal cual del Catálogo con «el precio ya incluye el impuesto».
  def included_gross
    item = catalog_item
    return nil unless item&.price_includes_tax? && discount_percent.to_d.zero? && all_tax_percent.positive?

    gross = (unit_price.to_d * (1 + (all_tax_percent / 100))).round(2)
    (gross * quantity.to_d).round(2) if item.quote_unit_price(gross) == unit_price.to_d
  end

  # Sus retenciones (Quotes::Withholdings), cada una redondeada como en la factura. Cuentan solo si la cotización
  # tiene apply_withholdings.
  def withholding_amount
    Array(withholdings).sum { |row| (net_amount * row['percent'].to_d / 100).round(2) }
  end

  private

  def take_unit_cost
    cost = catalog_item&.cost
    return if cost.nil?

    rate = source_unit_price.to_d.positive? ? unit_price.to_d / source_unit_price.to_d : 1
    self.unit_cost = (cost.to_d * rate).round(2)
  end

  def compute_total
    self.total = net_amount + tax_amount
  end
end
