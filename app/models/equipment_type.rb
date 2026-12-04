# == Schema Information
#
# Table name: equipment_types
#
#  id               :bigint           not null, primary key
#  active           :boolean          default(TRUE), not null
#  fields           :jsonb            not null
#  identifier_label :string           default("Serie"), not null
#  intake_items     :jsonb            not null
#  meter_unit       :string
#  name             :string           not null
#  plural           :string
#  position         :integer          default(0), not null
#  preset           :string
#  technician_label :string           default("Técnico"), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :bigint           not null
#
# Indexes
#
#  index_equipment_types_on_account_id  (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#
# Plan-Servicio-Taller-Equipos T1 — un tipo de equipo que recibe el taller (Vehículo, Montacargas, Computadora…):
# cómo le dice el negocio al equipo y al técnico, por qué se identifica, qué medidor de uso tiene, sus campos propios y
# la hoja de recepción (lo que se revisa al recibirlo). Catálogos › Tipos de taller; plantillas en Workshop::Presets.
#
#   fields        [{ 'key' => 'vin', 'label' => 'VIN', 'type' => 'text|number|date|list', 'options' => [], 'required' => false }]
#   intake_items  [{ 'key' => 'fuel', 'label' => 'Gasolina', 'kind' => 'yes_no|level|text|photo', 'required' => true }]
class EquipmentType < ApplicationRecord
  FIELD_TYPES = %w[text number date list].freeze
  INTAKE_KINDS = %w[yes_no level text photo].freeze
  METER_UNITS = %w[km horas].freeze
  MAX_ITEMS = 40

  belongs_to :account
  has_many :customer_assets, dependent: :nullify

  validates :name, presence: true, length: { maximum: 60 }
  validates :identifier_label, :technician_label, presence: true, length: { maximum: 40 }
  validates :meter_unit, inclusion: { in: METER_UNITS }, allow_blank: true
  validate :lists_are_valid

  before_validation :normalize_lists

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }

  def plural_name = plural.presence || "#{name}s"

  def meter? = meter_unit.present?

  # Las palabras del tipo para los textos que ve el cliente («Recibimos tu montacargas»).
  def words
    { 'equipment' => name, 'equipment_plural' => plural_name, 'identifier' => identifier_label,
      'technician' => technician_label, 'meter' => meter_unit }
  end

  private

  def normalize_lists
    self.fields = normalize(fields, :type, FIELD_TYPES)
    self.intake_items = normalize(intake_items, :kind, INTAKE_KINDS)
  end

  def normalize(list, kind_key, kinds)
    Array(list).first(MAX_ITEMS).filter_map { |raw| normalize_row(raw.to_h.stringify_keys, kind_key.to_s, kinds) }
  end

  def normalize_row(row, kind_key, kinds)
    label = row['label'].to_s.squish.first(80)
    return if label.blank?

    key = row['key'].to_s.parameterize(separator: '_').presence || label.parameterize(separator: '_')
    { 'key' => key.first(40), 'label' => label, kind_key => row[kind_key].to_s.presence_in(kinds) || kinds.first,
      'required' => ActiveModel::Type::Boolean.new.cast(row['required']) || false,
      'options' => options(row['options']) }
  end

  def options(list) = Array(list).map { |o| o.to_s.squish.first(60) }.compact_blank.first(20)

  def lists_are_valid
    [fields, intake_items].each do |list|
      keys = list.pluck('key')
      errors.add(:base, 'Hay dos renglones con el mismo nombre.') if keys.uniq.size != keys.size
    end
  end
end
