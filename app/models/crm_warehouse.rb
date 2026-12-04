# frozen_string_literal: true

# CrmZeus K0.1 — almacén (ABC de master2 7aa2b335c). `is_default` es el «principal» de master2 (`ES_PPAL`):
# siempre hay exactamente uno (el primero que se da de alta lo es), no se desmarca (se cambia marcando otro), no se
# desactiva ni se borra; es el que propone la cotización. Nombre y nombre abreviado no se repiten en la cuenta, sin
# importar mayúsculas ni acentos. `erp_id`/`erp_synced_at` = liga con el almacén del ERP.
#
# == Schema Information
#
# Table name: crm_warehouses
#
#  id            :bigint           not null, primary key
#  active        :boolean          default(TRUE), not null
#  erp_synced_at :datetime
#  is_default    :boolean          default(FALSE), not null
#  name          :string(50)       not null
#  short_name    :string(30)       not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  account_id    :bigint           not null
#  erp_id        :string
#
# Indexes
#
#  index_crm_warehouses_on_erp_id          (account_id,erp_id) UNIQUE WHERE (erp_id IS NOT NULL)
#  index_crm_warehouses_one_main           (account_id) UNIQUE WHERE is_default
#  index_crm_warehouses_unique_name        (account_id, lower((name)::text)) UNIQUE
#  index_crm_warehouses_unique_short_name  (account_id, lower((short_name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
class CrmWarehouse < ApplicationRecord
  include CrmCatalogEntry

  crm_catalog_entry

  MAIN_REQUIRED = 'Debe existir un almacén principal; para cambiarlo, marque otro almacén como principal.'
  MAIN_ACTIVE = 'El almacén principal no se puede desactivar.'

  before_validation { self.short_name = short_name.to_s.squish }
  before_validation :first_is_main, on: :create

  validates :name, length: { maximum: 50 }
  validates :short_name, presence: true, length: { maximum: 30 }
  validates :short_name, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :erp_id, uniqueness: { scope: :account_id }, allow_nil: true
  validate :names_unique_without_accents
  validate :keeps_main

  # Antes de guardar (no después, como el resto de los catálogos): el índice deja un solo principal por cuenta.
  before_save :demote_other_main, if: -> { is_default? && will_save_change_to_is_default? }
  before_destroy :check_not_main, prepend: true

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:name) }

  def self.normalize(value)
    I18n.transliterate(value.to_s.squish).downcase
  end

  def self.main_for(account)
    where(account: account).find_by(is_default: true)
  end

  private

  def first_is_main
    self.is_default = true if account && !self.class.exists?(account_id: account_id, is_default: true)
  end

  # «Almacén Norte» y «almacen norte» son el mismo (master2 `valueExists`: sin acentos ni mayúsculas).
  def names_unique_without_accents
    return if account_id.nil?

    others = self.class.where(account_id: account_id).where.not(id: id).pluck(:name, :short_name)
    { name: 0, short_name: 1 }.each do |attribute, index|
      value = self.class.normalize(self[attribute])
      next if value.blank? || others.none? { |row| self.class.normalize(row[index]) == value }

      errors.add(attribute, :taken) unless errors.of_kind?(attribute, :taken)
    end
  end

  def keeps_main
    errors.add(:base, MAIN_REQUIRED) if persisted? && is_default_was && !is_default?
    errors.add(:base, MAIN_ACTIVE) if is_default? && !active?
  end

  def demote_other_main
    self.class.where(account_id: account_id, is_default: true).where.not(id: id)
        .update_all(is_default: false, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def check_not_main
    return unless is_default?

    errors.add(:base, 'El almacén principal no se puede eliminar.')
    throw :abort
  end
end
