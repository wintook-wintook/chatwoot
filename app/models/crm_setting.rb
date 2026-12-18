# == Schema Information
#
# Table name: crm_settings
#
#  id                    :bigint           not null, primary key
#  erp_connection        :jsonb
#  erp_fingerprint       :jsonb
#  require_delivery_date :boolean          default(FALSE), not null
#  show_article_notes    :boolean          default(TRUE), not null
#  show_kit_components   :boolean          default(FALSE), not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :bigint           not null
#
# Indexes
#
#  index_crm_settings_on_account_id  (account_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#

# CrmZeus Q3.1 — parámetros de CrmZeus de la cuenta (preferencias de la empresa en CRMZeus).
# Si la cuenta nunca los ha guardado, valen los de omisión de la tabla (sin crear el renglón).
class CrmSetting < ApplicationRecord
  # S0 — ERP de los que se sincroniza (orden decidido: Contpaq → MyBusiness → Microsip → SAE).
  SYNC_ERP_TYPES = %w[contpaq mybusiness microsip sae].freeze

  belongs_to :account
  # S0.1 (2026-12-18) — la conexión con el ERP es la de la integración «Sistema administrativo (ERP)»: vive en
  # `erp_connection` (jsonb, Crm::Sync::ErpConnection), aparte de Fuentes de conocimiento › Conexiones ERP.

  def self.for_account(account)
    account.crm_setting || account.build_crm_setting
  end

  def as_crm_json
    slice(:require_delivery_date, :show_article_notes, :show_kit_components, :erp_fingerprint)
      .merge(erp_connection: Crm::Sync::ErpConnection.json(account)&.slice('name', 'erp_type', 'engine'),
             erp_linked_count: Crm::Sync::Links.new(account).count) # S1: para avisar al cambiar la conexión
  end
end
