# CrmZeus K0.3 en el catálogo de develop (S0 corregido): las características que usa el producto (USAR_CARACTERISTICAS +
# CARACTERISTICA_ID1..3 de master2), con las mismas reglas que tenía CrmArticle.
module CatalogItemCharacteristics
  extend ActiveSupport::Concern

  CHARACTERISTIC_FIELDS = %i[uses_characteristics characteristic1_id characteristic2_id characteristic3_id].freeze

  included do
    belongs_to :characteristic1, class_name: 'CrmCharacteristic', optional: true
    belongs_to :characteristic2, class_name: 'CrmCharacteristic', optional: true
    belongs_to :characteristic3, class_name: 'CrmCharacteristic', optional: true

    before_validation :normalize_characteristics
    validate :characteristics_are_valid
  end

  # Las partidas cotizadas dependen de las características (master2 bloquea la sección si el artículo tiene documentos).
  def in_quotes?
    persisted? && QuoteItem.exists?(catalog_item_id: id)
  end

  private

  # master2: «Usa características» solo en almacenables que no son kit. Sin usarlas no se guardan; las elegidas se
  # recorren a los primeros lugares, sin repetirse.
  def normalize_characteristics
    self.uses_characteristics = false if !is_stockable? || is_kit?
    ids = uses_characteristics? ? characteristic_ids.compact.uniq : []
    (1..3).each { |n| self[:"characteristic#{n}_id"] = ids[n - 1] }
  end

  def characteristic_ids
    [characteristic1_id, characteristic2_id, characteristic3_id]
  end

  def characteristics_are_valid
    errors.add(:uses_characteristics, 'requiere elegir al menos una característica') if uses_characteristics? && characteristic_ids.none?
    chosen = [characteristic1, characteristic2, characteristic3].compact
    errors.add(:characteristic1_id, 'no pertenece a la cuenta') if chosen.any? { |item| item.account_id != account_id }
    characteristics_locked
  end

  def characteristics_locked
    return unless CHARACTERISTIC_FIELDS.any? { |field| will_save_change_to_attribute?(field) } && in_quotes?

    errors.add(:uses_characteristics, 'no se pueden cambiar: el producto ya está en cotizaciones')
  end
end
