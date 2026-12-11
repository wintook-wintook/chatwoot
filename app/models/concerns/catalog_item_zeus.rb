# Migración CRM Zeus — lo que el producto de Kontrolya tomó del artículo de Zeus (ver la migración
# AbsorbCrmZeusArticleFields):
#
#   status             ESTATUS de Microsip (A activo, B baja, C compras suspendidas, V ventas suspendidas, S suspendido).
#                      `active` lo sigue: baja = inactivo. Se cotiza lo activo que no tiene las ventas suspendidas.
#   catalog_status     «por catalogar»: lo que se da de alta desde una cotización hasta que alguien lo revisa
#   is_kit             sus componentes (kit_components); un kit no va dentro de otro
#   list_prices        su precio en cada lista de precios
#   extra_tax_rate_ids impuestos trasladados además del principal (IEPS…): se suman al % de la partida
#   crm_currency       su moneda del catálogo de monedas (CatalogCurrencies); `currency` guarda la copia del código
module CatalogItemZeus
  extend ActiveSupport::Concern

  STATUS_LABELS = { 'active' => 'activo', 'inactive' => 'de baja', 'purchases_suspended' => 'compras suspendidas',
                    'sales_suspended' => 'ventas suspendidas', 'suspended' => 'suspendido' }.freeze
  NOT_SELLABLE = %w[inactive sales_suspended suspended].freeze
  DUPLICATE_NAME = 'ya existe en el catálogo'.freeze
  NO_ISO = 'necesita clave ISO (MXN, USD…) en el catálogo de monedas'.freeze

  included do
    # Mismas letras que ESTATUS de los artículos de Microsip; mismos valores que ES_CATALOGADO (S → 1, N → 2).
    enum status: { active: 'A', inactive: 'B', purchases_suspended: 'C', sales_suspended: 'V', suspended: 'S' }, _prefix: :status
    enum catalog_status: { catalogued: 1, uncatalogued: 2 }

    belongs_to :created_by, class_name: 'User', optional: true
    belongs_to :updated_by, class_name: 'User', optional: true
    has_many :kit_components, -> { order(:position, :id) }, class_name: 'CatalogItemComponent', foreign_key: :kit_id,
                                                            inverse_of: :kit, dependent: :destroy
    has_many :component_uses, class_name: 'CatalogItemComponent', foreign_key: :component_id, inverse_of: :component,
                              dependent: :destroy
    has_many :list_prices, class_name: 'CatalogItemPrice', inverse_of: :catalog_item, dependent: :destroy
    # `currency` ya es la columna del código: la moneda del catálogo va como crm_currency.
    belongs_to :crm_currency, class_name: 'CrmCurrency', foreign_key: :currency_id, optional: true, inverse_of: false

    before_validation :normalize_zeus
    validates :name, uniqueness: { scope: :account_id, case_sensitive: false, message: DUPLICATE_NAME }
    validates :purchase_unit, length: { maximum: 20 }
    validates :purchase_unit_content, numericality: { greater_than: 0 }
    validates :unit_weight, numericality: { greater_than_or_equal_to: 0 }
    validates :suspension_reason, length: { maximum: 250 }
    validate :kit_is_not_component, if: :is_kit?
    validate :extra_taxes_valid
    validate :currency_of_account

    scope :sellable, -> { where(active: true).where.not(status: NOT_SELLABLE) }
    # Filtros de la lista: «uncatalogued» (no catalogados) o «catalogued» (pestañas del Catálogo) y «true» (lo que se
    # cotiza).
    scope :zeus_filtered, lambda { |catalog_status, sellable|
      items = %w[uncatalogued catalogued].include?(catalog_status.to_s) ? where(catalog_status: catalog_status.to_s) : all
      sellable.to_s == 'true' ? items.sellable : items
    }
  end

  def status_label = STATUS_LABELS[status]
  def sellable? = active? && NOT_SELLABLE.exclude?(status)

  def extra_tax_rates
    return TaxRate.none if extra_tax_rate_ids.blank? || account.nil?

    account.tax_rates.transfer.where(id: extra_tax_rate_ids).order(:id)
  end

  # Lo que se copia a la partida: [{ 'id', 'name', 'percent' }]
  def quote_extra_taxes = extra_tax_rates.map { |rate| rate.snapshot.merge('percent' => rate.exempt ? 0.0 : rate.percent.to_f) }

  # El precio en una lista (nil si no tiene); sin lista, el base.
  def price_in(price_list_id)
    return price if price_list_id.blank?

    row = list_prices.detect { |p| p.price_list_id == price_list_id.to_i }
    row ? row.price : price
  end

  # Los componentes del kit para la partida, ya multiplicados por la cantidad del kit.
  def quote_components(kit_quantity = 1)
    return [] unless is_kit?

    kit_components.includes(:component).map do |row|
      row.snapshot.merge('quantity' => (row.quantity.to_d * kit_quantity.to_d).round(5).to_f)
    end
  end

  def catalog!(user = nil)
    update!(catalog_status: :catalogued, cataloged_at: Time.current, updated_by: user || updated_by)
  end

  private

  def normalize_zeus
    self.name = name.to_s.squish
    self.purchase_unit = purchase_unit.to_s.strip.presence
    self.suspension_reason = suspension_reason.to_s.strip.presence
    clean_extra_taxes
    link_currency
    sync_active_and_status
    self.cataloged_at ||= Time.current if catalogued?
  end

  # La moneda elegida pone su código; si llega solo el código (CSV, API, Dali) se busca o se crea la moneda.
  def link_currency
    return unless account

    self.crm_currency = CatalogCurrencies.for_code(account, currency) || CatalogCurrencies.default_for(account) unless currency_chosen?
    code = crm_currency&.iso_code
    self.currency = code if code
  end

  # Ya trae su moneda: la acaban de elegir, o la tenía y no llegó otro código.
  def currency_chosen?
    return crm_currency.present? if will_save_change_to_currency_id?

    currency_id.present? && !will_save_change_to_currency?
  end

  def currency_of_account
    return unless crm_currency

    errors.add(:currency_id, :invalid) if crm_currency.account_id != account_id
    errors.add(:currency_id, NO_ISO) if crm_currency.iso_code.blank?
  end

  # Sin repetidos ni el principal.
  def clean_extra_taxes
    self.extra_tax_rate_ids = Array(extra_tax_rate_ids).compact_blank.map(&:to_i).uniq - [tax_rate_id].compact
  end

  # `active` y el estatus van juntos: dar de baja (B) = inactivo; reactivar regresa a A.
  def sync_active_and_status
    if will_save_change_to_status?
      self.active = !status_inactive?
    elsif will_save_change_to_active?
      self.status = active ? 'active' : 'inactive'
    end
    return unless status_active?

    self.suspended_on = nil
    self.suspension_reason = nil
  end

  def kit_is_not_component
    return unless persisted? && component_uses.exists?

    names = CatalogItem.where(id: component_uses.select(:kit_id)).order(:name).pluck(:name).map { |n| "«#{n}»" }.join(', ')
    errors.add(:is_kit, "no aplica: es componente de #{names}")
  end

  def extra_taxes_valid
    return if extra_tax_rate_ids.blank?

    errors.add(:extra_tax_rate_ids, :invalid) if extra_tax_rates.count != extra_tax_rate_ids.size
  end
end
