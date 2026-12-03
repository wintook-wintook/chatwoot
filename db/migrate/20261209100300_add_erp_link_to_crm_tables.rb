# CrmZeus S0 — sincronización con el ERP:
# - `crm_settings.external_db_connection_id`: qué «Conexión ERP» usa CrmZeus (el tipo de ERP sale de la conexión,
#   como MODO_USO de master2).
# - Liga con el registro del ERP en las tablas que master2 liga en Contpaq (`addTables`: CLIENTE_ID, ARTICULO_ID,
#   VENDEDOR_ID, MONEDA_ID, TIPO_CLIENTE_ID, CALIFICACION_ID, DIR_CLI_ID, PRECIO_EMPRESA_ID1..10; MyBusiness agrega
#   zonas). La liga vive en Wintook (no se escribe en el ERP): `erp_id` (id del ERP como texto) + `erp_synced_at`.
#   Almacenes y características ya la traen (K0.1, K0.3).
class AddErpLinkToCrmTables < ActiveRecord::Migration[7.0]
  LINKED = %i[crm_sellers crm_currencies crm_articles crm_organizations crm_organization_addresses].freeze

  def change
    add_reference :crm_settings, :external_db_connection, foreign_key: { on_delete: :nullify }, index: true

    (LINKED + [:crm_lookups]).each do |table|
      change_table table, bulk: true do |t|
        t.string :erp_id
        t.datetime :erp_synced_at
      end
    end
    LINKED.each do |table|
      add_index table, [:account_id, :erp_id], unique: true, where: 'erp_id IS NOT NULL', name: "index_#{table}_on_erp_id"
    end
    # Tipos de cliente, calificaciones, zonas y listas de precios comparten tabla: la liga es por catálogo.
    add_index :crm_lookups, [:account_id, :kind, :erp_id], unique: true, where: 'erp_id IS NOT NULL',
                                                           name: 'index_crm_lookups_on_erp_id'
  end
end
