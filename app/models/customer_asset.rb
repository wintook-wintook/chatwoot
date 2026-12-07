# == Schema Information
#
# Table name: customer_assets
#
#  id                :bigint           not null, primary key
#  active            :boolean          default(TRUE), not null
#  brand             :string
#  fields            :jsonb            not null
#  identifier        :string
#  identifier_key    :string
#  installed_on      :date
#  location          :string
#  meter_read_at     :datetime
#  meter_value       :decimal(12, 1)
#  model             :string
#  name              :string           not null
#  notes             :text
#  serial            :string
#  warranty_until    :date
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  contact_id        :bigint           not null
#  equipment_type_id :bigint
#  organization_id   :bigint
#
# Indexes
#
#  index_customer_assets_on_account_id          (account_id)
#  index_customer_assets_on_account_identifier  (account_id,identifier_key) UNIQUE WHERE (identifier_key IS NOT NULL)
#  index_customer_assets_on_contact_id          (contact_id)
#  index_customer_assets_on_equipment_type_id   (equipment_type_id)
#  index_customer_assets_on_organization_id     (organization_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => cascade
#  fk_rails_...  (equipment_type_id => equipment_types.id) ON DELETE => nullify
#  fk_rails_...  (organization_id => organizations.id) ON DELETE => nullify
#

# Plan-Trabajo-Campo R4 — un equipo del cliente (p. ej. un minisplit): marca,
# modelo, serie y dónde está. Sus órdenes de trabajo son su historial.
# Plan-Servicio-Taller-Equipos T1 — con su tipo de equipo (EquipmentType): el identificador principal (placas, número
# económico, serie), único por cuenta y que se busca sin importar mayúsculas ni guiones (identifier_key); sus campos
# propios (`fields`) y su última lectura del medidor. El historial sigue al equipo aunque cambie de dueño.
class CustomerAsset < ApplicationRecord
  belongs_to :account
  # Sin contacto cuando es de la organización (se dio de alta desde ella); siempre tiene uno de los dos.
  belongs_to :contact, optional: true
  belongs_to :default_driver, class_name: 'Contact', optional: true # Flotilla: chofer habitual del camión
  belongs_to :equipment_type, optional: true
  include OrganizationLinked # Plan-Organizaciones O2
  include ContactOrOrganization
  has_many :case_tickets, dependent: :nullify
  has_many :maintenance_plans, dependent: :nullify
  has_many :equipment_readings, dependent: :destroy

  validates :name, presence: true, length: { maximum: 200 }
  validates :identifier, length: { maximum: 60 }
  validates :identifier_key, uniqueness: { scope: :account_id }, allow_nil: true
  validate :contact_in_account
  validate :type_in_account
  validate :delivery_vehicle_internal, if: :delivery_vehicle?

  before_validation :normalize_identifier
  before_validation :delivery_only_internal

  # «ABC-123», «abc 123» y «ABC123» son el mismo.
  def self.identifier_key(text) = text.to_s.upcase.gsub(/[^[:alnum:]]/, '').presence

  def self.find_by_identifier(account, text)
    key = identifier_key(text)
    key && account.customer_assets.find_by(identifier_key: key)
  end

  # «Montacargas · ECO-12» / «Minisplit» (sin tipo).
  def display_name
    [equipment_type&.name || name, identifier.presence].compact.uniq.join(' · ')
  end

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:name, :id) }

  def under_warranty?
    warranty_until.present? && warranty_until >= Date.current
  end

  private

  def contact_in_account
    errors.add(:contact, 'no es de la cuenta') if contact && contact.account_id != account_id
  end

  def type_in_account
    errors.add(:equipment_type, 'no es de la cuenta') if equipment_type && equipment_type.account_id != account_id
  end

  def normalize_identifier
    self.identifier = identifier.to_s.squish.presence
    self.identifier_key = self.class.identifier_key(identifier)
    self.fields = fields.to_h.transform_values { |v| v.is_a?(String) ? v.strip.first(200) : v }.compact_blank
  end

  # Venta en ruta: solo un equipo de tu empresa (uso interno) puede ser de reparto. Si deja de serlo (cambia de
  # dueño), se desmarca solo; marcar uno de un cliente se rechaza.
  def internal_org?
    organization_id.present? && account.internal_org_ids.include?(organization_id)
  end

  def delivery_only_internal
    self.delivery_vehicle = false if delivery_vehicle? && will_save_change_to_organization_id? && !internal_org?
  end

  def delivery_vehicle_internal
    errors.add(:delivery_vehicle, I18n.t('route_sales.errors.not_internal_asset')) unless internal_org?
  end
end
