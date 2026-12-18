# == Schema Information
#
# Table name: catalog_items
#
#  id                    :bigint           not null, primary key
#  active                :boolean          default(TRUE), not null
#  catalog_status        :integer          default("catalogued"), not null
#  cataloged_at          :datetime
#  category              :string
#  cost                  :decimal(14, 2)
#  currency              :string(3)        default("MXN"), not null
#  description           :text
#  duration_minutes      :integer
#  erp_synced_at         :datetime
#  extra_tax_rate_ids    :bigint           default([]), not null, is an Array
#  is_kit                :boolean          default(FALSE), not null
#  is_stockable          :boolean          default(TRUE), not null
#  kind                  :integer          default("product"), not null
#  name                  :string           not null
#  notes                 :text
#  price                 :decimal(14, 2)   default(0.0), not null
#  price_includes_tax    :boolean          default(FALSE), not null
#  purchase_unit         :string(20)
#  purchase_unit_content :decimal(18, 5)   default(1.0), not null
#  sat_code              :string
#  sku                   :string
#  status                :string(1)        default("active"), not null
#  suspended_on          :date
#  suspension_reason     :string(250)
#  unit                  :string
#  unit_weight           :decimal(18, 5)   default(0.0), not null
#  uses_characteristics  :boolean          default(FALSE), not null
#  variable_price        :boolean          default(FALSE), not null
#  withholding_rate_ids  :bigint           default([]), not null, is an Array
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :bigint           not null
#  catalog_category_id   :bigint
#  catalog_unit_id       :bigint
#  characteristic1_id    :bigint
#  characteristic2_id    :bigint
#  characteristic3_id    :bigint
#  created_by_id         :bigint
#  currency_id           :bigint
#  erp_id                :string
#  tax_rate_id           :bigint
#  updated_by_id         :bigint
#
# Indexes
#
#  index_catalog_items_on_account_id                      (account_id)
#  index_catalog_items_on_account_id_and_active_and_kind  (account_id,active,kind)
#  index_catalog_items_on_account_id_and_catalog_status   (account_id,catalog_status)
#  index_catalog_items_on_account_id_and_sku              (account_id,sku) UNIQUE WHERE (sku IS NOT NULL)
#  index_catalog_items_on_catalog_category_id             (catalog_category_id)
#  index_catalog_items_on_catalog_unit_id                 (catalog_unit_id)
#  index_catalog_items_on_characteristic1_id              (characteristic1_id)
#  index_catalog_items_on_characteristic2_id              (characteristic2_id)
#  index_catalog_items_on_characteristic3_id              (characteristic3_id)
#  index_catalog_items_on_currency_id                     (currency_id)
#  index_catalog_items_on_erp_id                          (account_id,erp_id) UNIQUE WHERE (erp_id IS NOT NULL)
#  index_catalog_items_on_tax_rate_id                     (tax_rate_id)
#  index_catalog_items_unique_name                        (account_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (catalog_category_id => catalog_categories.id)
#  fk_rails_...  (catalog_unit_id => catalog_units.id)
#  fk_rails_...  (characteristic1_id => crm_characteristics.id) ON DELETE => nullify
#  fk_rails_...  (characteristic2_id => crm_characteristics.id) ON DELETE => nullify
#  fk_rails_...  (characteristic3_id => crm_characteristics.id) ON DELETE => nullify
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (currency_id => crm_currencies.id) ON DELETE => nullify
#  fk_rails_...  (tax_rate_id => tax_rates.id)
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#

# Plan-Catalogo-Cotizaciones C1 — un producto, servicio o refacción del catálogo
# de la cuenta. Lo usan las cotizaciones (Ventas) y los materiales de las órdenes
# de trabajo (Servicio). No se borra: se desactiva, para no romper lo que ya lo usa.
# Categoría, unidad e impuesto salen de las listas de la cuenta (CatalogItemParameters).
class CatalogItem < ApplicationRecord
  KIND_ALIASES = {
    'producto' => 'product', 'servicio' => 'service', 'refaccion' => 'part', 'refacción' => 'part'
  }.freeze

  belongs_to :account
  # La foto del producto: la manda el agente de prospectos al recomendarlo (Motor2::Skills::Recommend).
  has_one_attached :image
  IMAGE_TYPES = %w[image/png image/jpeg image/webp].freeze
  MAX_IMAGE = 5.megabytes

  enum kind: { product: 0, service: 1, part: 2 }
  # Filtro de la lista por «Inventariable»: product = inventariables (también las refacciones), service = no.
  scope :of_kind, ->(kind) { kinds.key?(kind.to_s) ? where(kind: kind.to_s == 'product' ? %w[product part] : kind) : all } # rubocop:disable Style/NestedTernaryOperator

  before_validation :normalize
  after_update :update_contract_prices, if: -> { saved_change_to_price? || saved_change_to_currency? }
  # Migración CRM Zeus: el precio es el de la lista predeterminada (CatalogPriceLists); su renglón queda al día.
  after_save :sync_default_list_price, if: -> { saved_change_to_price? || saved_change_to_currency_id? }
  include CatalogItemParameters
  include CatalogItemZeus # Migración CRM Zeus: estatus, por catalogar, kits, listas de precios, impuestos adicionales
  include CatalogItemCharacteristics # CrmZeus K0.3: características que usa el producto

  validates :name, presence: true, length: { maximum: 200 }
  validates :sku, uniqueness: { scope: :account_id }, allow_nil: true
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validates :price, numericality: { greater_than_or_equal_to: 0 }
  validates :cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  # Cuánto dura el servicio (minutos): las citas de servicio de «Atención a clientes» ocupan esa duración en la agenda.
  validates :duration_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 5, less_than_or_equal_to: 720 }, allow_nil: true
  validate :image_ok, if: -> { image.attached? }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:name) }

  def self.search(term)
    return all if term.blank?

    like = "%#{sanitize_sql_like(term.to_s.strip)}%"
    where('catalog_items.name ILIKE :q OR catalog_items.sku ILIKE :q', q: like)
  end

  # «Servicio», «refacción», «product»… → la clave del enum (nil si no se reconoce).
  def self.kind_from(value)
    key = value.to_s.strip.downcase
    key = KIND_ALIASES.fetch(key, key)
    kinds.key?(key) ? key : nil
  end

  private

  def normalize
    self.name = name.to_s.strip
    %i[sku category unit].each { |field| self[field] = self[field].to_s.strip.presence }
    self.currency = currency.to_s.strip.upcase.presence || account_currency
    sync_kind_and_stockable
  end

  # Como en CRM Zeus, lo que decide es «Inventariable» (el formulario ya no tiene «Tipo»): marcado = producto (las
  # refacciones que ya había se quedan como refacción), sin marcar = servicio. Si solo llega el tipo (CSV, API, Dali),
  # de él sale «Inventariable».
  def sync_kind_and_stockable
    if will_save_change_to_kind? && !will_save_change_to_is_stockable?
      self.is_stockable = !service?
    elsif !is_stockable?
      self.kind = 'service'
    elsif service?
      self.kind = 'product'
    end
  end

  # Los contratos que siguen el precio de este producto (Contract#fill_catalog_price).
  def update_contract_prices
    Contract.where(catalog_item_id: id, price_from_catalog: true)
            .update_all(price: price, currency: currency, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def account_currency
    (account && CaseSetting.for_account(account).default_currency) || 'MXN'
  end

  # PNG, JPG o WEBP de hasta 5 MB (WhatsApp no manda otras).
  def image_ok
    errors.add(:image, 'debe ser PNG, JPG o WEBP') unless IMAGE_TYPES.include?(image.blob.content_type)
    errors.add(:image, 'debe pesar menos de 5 MB') if image.blob.byte_size > MAX_IMAGE
  end

  def sync_default_list_price = CatalogPriceLists.sync_item!(self)
end
