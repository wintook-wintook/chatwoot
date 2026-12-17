# == Schema Information
#
# Table name: unit_types
#
#  id               :bigint           not null, primary key
#  active           :boolean          default(TRUE), not null
#  aliases          :jsonb            not null
#  fields           :jsonb            not null
#  identifier_label :string           default("Clave"), not null
#  location_label   :string           default("Ubicación"), not null
#  name             :string           not null
#  plural           :string
#  position         :integer          default(0), not null
#  preset           :string
#  visit_label      :string           default("Visita"), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :bigint           not null
#
# Indexes
#
#  index_unit_types_on_account_id  (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#
# Plan-Venta-Unidades U1 — un tipo de unidad que vende la empresa (Auto, Lote, Propiedad, Equipo…): cómo le dice el
# negocio a la unidad, a su clave, a la visita y a dónde está, y sus campos propios con tipo. Catálogos › Tipos de
# unidad; plantillas en UnitSales::Presets. Mismo patrón que EquipmentType (Taller).
#
#   fields  [{ 'key' => 'year', 'label' => 'Año', 'type' => 'text|number|date|list', 'options' => [],
#              'required' => false, 'title' => true, 'prefix' => 'Mz', 'suffix' => 'm²' }]
#           title: entra al título que se arma solo, con su prefix / suffix («Mz 3», «160 m²»)
#           aliases: «también le dicen» de cada valor { 'Pick up' => ['troca', 'picop'] } (U2: el agente los entiende)
#   aliases ['carros', 'coches']  «también le dicen» al tipo (U2)
class UnitType < ApplicationRecord
  FIELD_TYPES = %w[text number date list].freeze
  MAX_FIELDS = 40

  belongs_to :account
  has_many :inventory_units, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 60 }
  validates :identifier_label, :visit_label, :location_label, presence: true, length: { maximum: 40 }
  validate :fields_are_valid

  before_validation :normalize_fields
  before_validation :normalize_aliases

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }

  def plural_name = plural.presence || "#{name}s"

  # Las palabras del tipo para la pantalla, el agente y Dali («Autos disponibles», «¿agendamos la prueba de manejo?»).
  def words
    { 'unit' => name, 'unit_plural' => plural_name, 'identifier' => identifier_label, 'visit' => visit_label,
      'location' => location_label }
  end

  def field(key) = fields.find { |row| row['key'] == key.to_s }

  def number_keys = fields.select { |row| row['type'] == 'number' }.pluck('key')

  # Cómo le puede decir el cliente al tipo: nombre, plural y «también le dicen».
  def names = ([name, plural_name] + Array(aliases)).compact_blank.uniq

  private

  def normalize_fields
    self.fields = Array(fields).first(MAX_FIELDS).filter_map { |raw| normalize_row(raw.to_h.stringify_keys) }
  end

  def normalize_row(row)
    label = row['label'].to_s.squish.first(80)
    return if label.blank?

    { 'key' => field_key(row, label), 'label' => label, 'type' => row['type'].to_s.presence_in(FIELD_TYPES) || 'text',
      'required' => boolean(row['required']), 'title' => boolean(row['title']), 'options' => options(row['options']),
      'prefix' => short(row['prefix']), 'suffix' => short(row['suffix']), 'aliases' => value_aliases(row['aliases']) }.compact
  end

  # { 'Pick up' => ['troca', 'picop'] }; sin palabras, nil.
  def value_aliases(raw)
    list = raw.to_h.to_a.first(30).filter_map do |value, words|
      words = words_list(words)
      [value.to_s.squish.first(60), words] if value.present? && words.any?
    end
    list.to_h.presence
  end

  def words_list(words)
    (words.is_a?(Array) ? words : words.to_s.split(',')).map { |w| w.to_s.squish.downcase.first(40) }.compact_blank.uniq.first(15)
  end

  def normalize_aliases
    self.aliases = words_list(aliases).first(15)
  end

  def field_key(row, label)
    key = row['key'].to_s.parameterize(separator: '_').presence || label.parameterize(separator: '_').presence || 'campo'
    key.first(40)
  end

  def options(list) = Array(list).map { |o| o.to_s.squish.first(60) }.compact_blank.first(30)

  def short(text) = text.to_s.squish.first(12).presence

  def boolean(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  # Los nombres de los campos son las columnas del CSV: no pueden repetirse ni llamarse como las de siempre.
  def fields_are_valid
    keys = fields.pluck('key')
    errors.add(:base, 'Hay dos campos con el mismo nombre.') if keys.uniq.size != keys.size
    base = (UnitSales::ImportColumns::BASE.except('location').values + [location_label]).map { |label| UnitSales::ImportColumns.plain(label) }
    taken = fields.pluck('label').select { |label| base.include?(UnitSales::ImportColumns.plain(label)) }
    errors.add(:base, "El campo «#{taken.first}» se llama igual que una columna de siempre; cámbiale el nombre.") if taken.any?
  end
end
