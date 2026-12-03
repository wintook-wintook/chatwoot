# == Schema Information
#
# Table name: crm_settings
#
#  id                        :bigint           not null, primary key
#  erp_fingerprint           :jsonb
#  require_delivery_date     :boolean          default(FALSE), not null
#  show_article_notes        :boolean          default(TRUE), not null
#  show_kit_components       :boolean          default(FALSE), not null
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#  account_id                :bigint           not null
#  external_db_connection_id :bigint
#
# Indexes
#
#  index_crm_settings_on_account_id                 (account_id) UNIQUE
#  index_crm_settings_on_external_db_connection_id  (external_db_connection_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (external_db_connection_id => external_db_connections.id) ON DELETE => nullify
#

# CrmZeus Q3.1 — parámetros de CrmZeus de la cuenta (preferencias de la empresa en CRMZeus).
# Si la cuenta nunca los ha guardado, valen los de omisión de la tabla (sin crear el renglón).
class CrmSetting < ApplicationRecord
  # S0 — ERP de los que se sincroniza (orden decidido: Contpaq → MyBusiness → Microsip → SAE).
  SYNC_ERP_TYPES = %w[contpaq mybusiness microsip sae].freeze

  belongs_to :account
  # S0 — la «Conexión ERP» de la que CrmZeus sincroniza; el tipo de ERP sale de ella (MODO_USO de master2).
  belongs_to :external_db_connection, optional: true

  validate :connection_is_usable, if: -> { external_db_connection_id.present? && will_save_change_to_external_db_connection_id? }

  def self.for_account(account)
    account.crm_setting || account.build_crm_setting
  end

  def as_crm_json
    slice(:require_delivery_date, :show_article_notes, :show_kit_components, :external_db_connection_id, :erp_fingerprint)
      .merge(erp_connection: self.class.connection_json(external_db_connection),
             erp_linked_count: Crm::Sync::Links.new(account).count) # S1: para avisar al cambiar la conexión
  end

  def self.connection_json(connection)
    connection&.slice(:id, :name, :erp_type, :engine, :active)
  end

  private

  def connection_is_usable
    connection = external_db_connection
    return errors.add(:external_db_connection, 'no pertenece a la cuenta') if connection.account_id != account_id

    errors.add(:external_db_connection, 'debe ser de Contpaq, MyBusiness POS, Microsip o SAE') unless SYNC_ERP_TYPES.include?(connection.erp_type)
  end
end
