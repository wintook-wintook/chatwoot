# == Schema Information
#
# Table name: inventory_units
#
#  id               :bigint           not null, primary key
#  code             :string
#  currency         :string           default("MXN"), not null
#  custom_title     :string
#  description      :text
#  listed_on        :date             not null
#  location         :string
#  map_url          :string
#  price            :decimal(14, 2)
#  sold_on          :date
#  status           :integer          default("available"), not null
#  title            :string           default(""), not null
#  values           :jsonb            not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :bigint           not null
#  cover_photo_id   :bigint
#  created_by_id    :bigint
#  owner_contact_id :bigint
#  unit_type_id     :bigint           not null
#
# Indexes
#
#  index_inventory_units_on_account_id_and_code    (account_id,code) UNIQUE WHERE ((code IS NOT NULL) AND ((code)::text <> ''::text))
#  index_inventory_units_on_account_id_and_status  (account_id,status)
#  index_inventory_units_on_owner_contact_id       (owner_contact_id)
#  index_inventory_units_on_unit_type_id           (unit_type_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (owner_contact_id => contacts.id) ON DELETE => nullify
#  fk_rails_...  (unit_type_id => unit_types.id) ON DELETE => restrict
#
# Plan-Venta-Unidades U1 — una unidad del inventario: pieza única que se vende una sola vez (un auto, un lote, una
# casa). Ventas › Inventario de unidades.
#
#   values        { 'year' => 2021, 'color' => 'Gris plata' }  los campos de su tipo (los de número, como número)
#   title         se arma solo con los campos «en el título» del tipo; custom_title lo reemplaza si se escribe
#   status        disponible · apartado · vendido · no disponible. Solo las disponibles se ofrecen.
#   listed_on     fecha de alta (días en inventario) · sold_on: cuándo se vendió (se pone sola al marcarla vendida)
#   cover_photo_id  la foto de portada (id del attachment); sin ella, la primera
class InventoryUnit < ApplicationRecord
  PHOTO_TYPES = %w[image/png image/jpeg image/webp].freeze
  MAX_PHOTO = 10.megabytes
  MAX_PHOTOS = 30
  CURRENCIES = %w[MXN USD].freeze

  belongs_to :account
  belongs_to :unit_type
  belongs_to :owner_contact, class_name: 'Contact', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  has_many_attached :photos

  enum status: { available: 0, reserved: 1, sold: 2, unavailable: 3 }

  validates :currency, inclusion: { in: CURRENCIES }
  validates :price, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :code, length: { maximum: 60 }, uniqueness: { scope: :account_id, case_sensitive: false }, allow_blank: true
  validates :custom_title, length: { maximum: 160 }
  validates :map_url, format: { with: %r{\Ahttps?://}i }, allow_blank: true
  validate :same_account
  validate :required_values

  before_validation :normalize
  before_save :track_sold_on

  scope :ordered, -> { order(listed_on: :desc, id: :desc) }

  def days_listed = (Date.current - listed_on).to_i

  def cover_photo
    return unless photos.attached?

    (cover_photo_id && photos.find { |photo| photo.id == cover_photo_id }) || photos.min_by(&:id)
  end

  def auto_title
    parts = unit_type&.fields.to_a.select { |row| row['title'] }.filter_map { |row| value_text(row) }
    parts.join(' ').presence || code.to_s
  end

  def value_text(row)
    value = values.to_h[row['key']]
    return if value.blank?

    text = row['type'] == 'number' ? format_number(value) : value.to_s
    [row['prefix'], text, row['suffix']].compact_blank.join(' ')
  end

  private

  def normalize
    self.code = code.to_s.squish.presence
    self.custom_title = custom_title.to_s.squish.presence
    self.listed_on ||= Date.current
    self.values = UnitSales::Values.normalize(unit_type, values) if unit_type
    self.title = (custom_title || auto_title).first(200)
  end

  def track_sold_on
    return unless will_save_change_to_status?

    self.sold_on = sold? ? (sold_on || Date.current) : nil
  end

  def format_number(value)
    number = value.to_d
    number == number.truncate ? number.to_i.to_s : number.to_s('F')
  end

  def same_account
    errors.add(:unit_type, 'no es de esta cuenta') if unit_type && unit_type.account_id != account_id
    errors.add(:owner_contact, 'no es de esta cuenta') if owner_contact && owner_contact.account_id != account_id
  end

  def required_values
    unit_type&.fields.to_a.select { |row| row['required'] }.each do |row|
      errors.add(:base, "Falta «#{row['label']}».") if values.to_h[row['key']].blank?
    end
  end
end
