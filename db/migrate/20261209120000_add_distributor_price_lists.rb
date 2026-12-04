# frozen_string_literal: true

# 2026-12-03 — rol «Distribuidor»: la lista de precios se marca «Para distribuidores» y cada distribuidor cotiza con
# la suya (account_users.price_list_id; si no tiene, la primera marcada).
class AddDistributorPriceLists < ActiveRecord::Migration[7.0]
  def change
    add_column :crm_lookups, :for_distributors, :boolean, default: false, null: false
    add_reference :account_users, :price_list, foreign_key: { to_table: :crm_lookups, on_delete: :nullify }, null: true
  end
end
