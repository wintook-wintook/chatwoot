# CrmZeus E1 — liga de la organización con su cliente en Kontrolya CRM Administrativo (CRMZeus), aparte del erp_id de la
# sincronización: CLIENTE_ID, CLAVE_CLIENTE_ID y DIR_CLI_ID de CRMZeus (sin los dos últimos cada actualización duplicaría la
# clave y el domicilio), cuándo se mandó por última vez y el último error (para «Reintentar»).
class AddCrmzeusLinkToOrganizations < ActiveRecord::Migration[7.0]
  def change
    change_table :organizations, bulk: true do |t|
      t.bigint :crmzeus_id
      t.bigint :crmzeus_key_id
      t.bigint :crmzeus_address_id
      t.datetime :crmzeus_synced_at
      t.text :crmzeus_error
    end
    add_index :organizations, [:account_id, :crmzeus_id], unique: true, where: 'crmzeus_id IS NOT NULL',
                                                          name: 'index_organizations_on_crmzeus_id'
  end
end
