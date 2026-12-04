# == Schema Information
#
# Table name: catalog_item_prices
#
#  id              :bigint           not null, primary key
#  currency        :string(3)
#  price           :decimal(14, 2)   default(0.0), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  catalog_item_id :bigint           not null
#  currency_id     :bigint
#  price_list_id   :bigint           not null
#
# Indexes
#
#  index_catalog_item_prices_on_account_id                         (account_id)
#  index_catalog_item_prices_on_catalog_item_id                    (catalog_item_id)
#  index_catalog_item_prices_on_catalog_item_id_and_price_list_id  (catalog_item_id,price_list_id) UNIQUE
#  index_catalog_item_prices_on_currency_id                        (currency_id)
#  index_catalog_item_prices_on_price_list_id                      (price_list_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (catalog_item_id => catalog_items.id) ON DELETE => cascade
#  fk_rails_...  (currency_id => crm_currencies.id) ON DELETE => nullify
#  fk_rails_...  (price_list_id => crm_lookups.id) ON DELETE => cascade
#
# Migración CRM Zeus — precio de un producto en una lista de precios (PRECIOS_ARTICULOS de Microsip). Las listas son
# las de CRM Zeus (crm_lookups kind price_list); la cotización elige una y toma de aquí el precio, o el base si no hay.
class CatalogItemPrice < ApplicationRecord
  DUPLICATE_MESSAGE = 'ya tiene precio en esta lista'.freeze

  belongs_to :account
  belongs_to :catalog_item, inverse_of: :list_prices
  belongs_to :price_list, class_name: 'CrmLookup'
  # Su moneda del catálogo; sin ella, la del producto. `currency` guarda la copia del código.
  belongs_to :crm_currency, class_name: 'CrmCurrency', foreign_key: :currency_id, optional: true, inverse_of: false

  before_validation :normalize

  validates :price, numericality: { greater_than_or_equal_to: 0 }
  validates :price_list_id, uniqueness: { scope: :catalog_item_id, message: DUPLICATE_MESSAGE }
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validate :price_list_of_account

  private

  def normalize
    self.account_id ||= catalog_item&.account_id
    link_currency
  end

  # La moneda elegida (de la cuenta) o la del producto; `currency` lleva su código.
  def link_currency
    self.crm_currency = nil unless crm_currency&.account_id == account_id
    self.crm_currency ||= catalog_item&.crm_currency
    self.currency = crm_currency&.iso_code || fallback_code
  end

  def fallback_code = catalog_item&.currency || currency.to_s.strip.upcase.presence

  def price_list_of_account
    return unless price_list

    errors.add(:price_list, :invalid) if !price_list.price_list? || price_list.account_id != account_id
  end
end
