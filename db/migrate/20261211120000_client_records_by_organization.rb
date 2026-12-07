# frozen_string_literal: true

# Registros de la organización sin contacto (2026-12-07): un equipo o un contrato que se da de alta desde la organización
# es de la empresa y no lleva contacto; el contacto es opcional y se puede cambiar. Siempre tiene uno de los dos.
# Al borrar un contacto, lo suyo que es de una organización se queda en ella (antes se borraba con él).
# La organización tiene su contacto principal: a él van los avisos de lo que no tiene contacto.
class ClientRecordsByOrganization < ActiveRecord::Migration[7.0]
  TABLES = %i[customer_assets contracts].freeze

  def up
    TABLES.each do |table|
      change_column_null table, :contact_id, true
      add_check_constraint table, 'contact_id IS NOT NULL OR organization_id IS NOT NULL', name: "#{table}_contact_or_organization"
      remove_foreign_key table, :contacts
      add_foreign_key table, :contacts, on_delete: :nullify
    end
    add_reference :organizations, :primary_contact, foreign_key: { to_table: :contacts, on_delete: :nullify }
  end

  def down
    remove_reference :organizations, :primary_contact
    TABLES.each do |table|
      remove_check_constraint table, name: "#{table}_contact_or_organization"
      remove_foreign_key table, :contacts
      add_foreign_key table, :contacts, on_delete: :cascade
      execute("DELETE FROM #{table} WHERE contact_id IS NULL")
      change_column_null table, :contact_id, false
    end
  end
end
