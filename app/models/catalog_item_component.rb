# == Schema Information
#
# Table name: catalog_item_components
#
#  id             :bigint           not null, primary key
#  position       :integer          default(0), not null
#  quantity       :decimal(18, 5)   default(1.0), not null
#  replaceable    :boolean          default(FALSE), not null
#  units_editable :boolean          default(FALSE), not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  account_id     :bigint           not null
#  component_id   :bigint           not null
#  kit_id         :bigint           not null
#
# Indexes
#
#  index_catalog_item_components_on_account_id               (account_id)
#  index_catalog_item_components_on_component_id             (component_id)
#  index_catalog_item_components_on_kit_id                   (kit_id)
#  index_catalog_item_components_on_kit_id_and_component_id  (kit_id,component_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (component_id => catalog_items.id) ON DELETE => cascade
#  fk_rails_...  (kit_id => catalog_items.id) ON DELETE => cascade
#
# Migración CRM Zeus — componente de un producto kit (JUEGOS_DET de Microsip): qué producto lleva y cuántas unidades.
# Al cotizar, el kit se desglosa en sus componentes (sin precio: el precio es el del kit). «Reemplazable» deja cambiar
# el componente por otro en la cotización y «Unidades editables», su cantidad.
class CatalogItemComponent < ApplicationRecord
  DUPLICATE_MESSAGE = 'ya está en este kit'.freeze

  belongs_to :account
  belongs_to :kit, class_name: 'CatalogItem', inverse_of: :kit_components
  belongs_to :component, class_name: 'CatalogItem'

  before_validation { self.account_id ||= kit&.account_id }

  validates :quantity, numericality: { greater_than: 0 }
  validates :component_id, uniqueness: { scope: :kit_id, message: DUPLICATE_MESSAGE }
  validate :component_is_valid

  # Lo que se copia a la partida de la cotización (quote_items.components), por cada kit.
  def snapshot
    { 'catalog_item_id' => component_id, 'name' => component.name, 'sku' => component.sku, 'unit' => component.unit,
      'per_kit' => quantity.to_f, 'replaceable' => replaceable, 'units_editable' => units_editable }
  end

  private

  def component_is_valid
    return unless component

    errors.add(:component, 'no pertenece a la cuenta') if component.account_id != account_id
    errors.add(:component, 'no puede ser el mismo kit') if kit && component.id == kit.id
    errors.add(:component, 'no puede ser otro kit') if component.is_kit?
  end
end
