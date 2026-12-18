# frozen_string_literal: true

# CrmZeus S3 — días de crédito del cliente en el ERP → condición de pago de Wintook (master2 `validate.clientes`: la
# condición cuyo plazo mayor son esos días; si no hay, la crea «Crédito N días»). Sin parcialidades cuenta como 0 días.
#
#   term, created = Crm::Sync::CreditTerm.for(account, 15)
module Crm::Sync::CreditTerm
  module_function

  def for(account, days)
    days = days.to_i.clamp(0, nil)
    terms = account.payment_terms.includes(:installments).order(active: :desc, id: :asc)
    found = terms.find { |term| term.installments.map(&:days).max.to_i == days } || terms.find_by('LOWER(name) = ?', name(days).downcase)
    return [found, false] if found

    [account.payment_terms.create!(name: name(days), installments_attributes: [{ account: account, days: days, percent: 100 }]), true]
  end

  def name(days) = days.zero? ? 'Contado' : "Crédito #{days} días"
end
