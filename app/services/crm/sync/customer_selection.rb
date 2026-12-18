# frozen_string_literal: true

# CrmZeus S3 — qué clientes del ERP se traen (filtros de Crm::Sync::Selection: fecha, los primeros N, código).
class Crm::Sync::CustomerSelection < Crm::Sync::Selection
  private

  def index(code) = @reader.customer_index(code: code)
  def fetch(ids) = @reader.customers(ids)
  def linked = @account.organizations.where.not(erp_id: nil)
  def retired_ids = Crm::Sync::CustomerRetirement.retired(linked).pluck(:erp_id)
end
