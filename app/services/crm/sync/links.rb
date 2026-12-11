# frozen_string_literal: true

# CrmZeus S1 — las ligas con el ERP de la cuenta: cuántas hay y «Desligar todo» (equivale a actualizar el LIGA_ID de
# master2). Desligar conserva los datos; solo borra erp_id/erp_synced_at y la huella, para empezar con otra empresa.
# S0 corregido: organizations, catalog_items y account_users.erp_seller_id en lugar de las crm_*.
class Crm::Sync::Links
  def initialize(account)
    @account = account
  end

  def count
    scopes.sum { |scope| scope.where.not(erp_id: nil).count } + sellers.count
  end

  def unlink_all!
    ActiveRecord::Base.transaction do
      # rubocop:disable Rails/SkipsModelValidations
      scopes.each { |scope| scope.where.not(erp_id: nil).update_all(erp_id: nil, erp_synced_at: nil) }
      sellers.update_all(erp_seller_id: nil)
      # rubocop:enable Rails/SkipsModelValidations
      CrmSetting.for_account(@account).tap { |setting| setting.update!(erp_fingerprint: nil) if setting.persisted? }
    end
  end

  private

  def scopes
    [@account.crm_lookups, @account.crm_sellers, @account.crm_currencies, @account.crm_warehouses,
     @account.crm_characteristics, CrmCharacteristicValue.where(characteristic_id: @account.crm_characteristics.select(:id)),
     @account.catalog_items, @account.organizations, CrmOrganizationAddress.where(account_id: @account.id)]
  end

  # Vendedor del ERP ↔ usuario de la cuenta (account_users.erp_seller_id).
  def sellers
    @account.account_users.where.not(erp_seller_id: nil)
  end
end
