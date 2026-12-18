# frozen_string_literal: true

# == Schema Information
#
# Table name: crm_characteristics
#
#  id            :bigint           not null, primary key
#  erp_synced_at :datetime
#  name          :string(60)       not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  account_id    :bigint           not null
#  erp_id        :string
#
# Indexes
#
#  index_crm_characteristics_on_erp_id    (account_id,erp_id) UNIQUE WHERE (erp_id IS NOT NULL)
#  index_crm_characteristics_unique_name  (account_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
class CrmCharacteristic < ApplicationRecord
  include CrmCatalogEntry

  crm_catalog_entry

  has_many :values, -> { order(:position, :id) }, class_name: 'CrmCharacteristicValue', foreign_key: :characteristic_id,
                                                  inverse_of: :characteristic, dependent: :destroy
  accepts_nested_attributes_for :values, allow_destroy: true

  validates :name, length: { maximum: 60 }
  validates :erp_id, uniqueness: { scope: :account_id }, allow_nil: true
  validate :name_unique_without_accents
  validate :value_names_unique
  validate :value_codes_unique

  scope :ordered, -> { order(:name) }

  def self.normalize(value)
    I18n.transliterate(value.to_s.squish).downcase
  end

  # Productos del catálogo que la usan en cualquiera de sus tres lugares.
  def catalog_items
    using_it(CatalogItem)
  end

  # Para no borrarla: los productos y, mientras exista la tabla, los crm_articles (también la apuntan).
  def articles_count
    catalog_items.count + using_it(CrmArticle).count
  end

  private

  def using_it(model)
    model.where(account_id: account_id)
         .where('characteristic1_id = :id OR characteristic2_id = :id OR characteristic3_id = :id', id: id)
  end

  # master2 `utils.validate`: «Color» y «Cólor» son la misma (las mayúsculas ya las cuida CrmCatalogEntry).
  def name_unique_without_accents
    return if account_id.nil? || errors.of_kind?(:name, :taken)

    value = self.class.normalize(name)
    taken = self.class.where(account_id: account_id).where.not(id: id).pluck(:name).any? { |other| self.class.normalize(other) == value }
    errors.add(:name, :taken) if taken
  end

  # master2 lo revisa al capturar el valor («Ya está registrado otro valor con el mismo nombre»).
  def value_names_unique
    repeated = repeated_values(:name) { |value| self.class.normalize(value) }
    errors.add(:values, "tienen nombres repetidos: #{repeated.join(', ')}") if repeated.any?
  end

  # Decisión 2026-12-01: la clave (opcional) tampoco se repite dentro de la característica, sin importar mayúsculas.
  # (master2 no la valida en el ABC; al sincronizar Contpaq la valida contra todos los valores.)
  def value_codes_unique
    repeated = repeated_values(:code) { |value| value.to_s.strip.downcase }
    errors.add(:values, "tienen claves repetidas: #{repeated.join(', ')}") if repeated.any?
  end

  # «Rojo», «Azul»: los que se repiten entre los valores que quedan (los que se quitan no cuentan).
  def repeated_values(field)
    live = values.reject(&:marked_for_destruction?).select { |item| item[field].present? }
    live.group_by { |item| yield(item[field]) }.values.select { |group| group.size > 1 }
        .map { |group| "«#{group.first[field].to_s.squish}»" }
  end
end
