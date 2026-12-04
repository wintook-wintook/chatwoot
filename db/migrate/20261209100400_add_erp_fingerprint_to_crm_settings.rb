# CrmZeus S1 — huella de la empresa del ERP con la que se sincronizó (decisión 2026-12-02): tipo de ERP, id único de la
# empresa (Contpaq CGUIDEMPRESA), RFC y nombre, leídos del propio ERP. Antes de cada sincronización se compara para no
# mezclar registros de otra empresa si se cambia la conexión (equivale al LIGA_ID que master2 escribe en el ERP).
class AddErpFingerprintToCrmSettings < ActiveRecord::Migration[7.0]
  def change
    add_column :crm_settings, :erp_fingerprint, :jsonb
  end
end
