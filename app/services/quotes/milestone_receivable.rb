# frozen_string_literal: true

# Plan-Organizador-Sectores F1.6 — un hito que vence entra a Cobranza: su Receivable con fuente propia («kontrolya»),
# así la importación de cartera (Receivables::Snapshot) no lo cierra (solo cierra los de su misma fuente). El cliente
# de Cobranza es el que ya exista para esa organización o contacto; si no hay, uno ligado.
module Quotes::MilestoneReceivable
  SOURCE = 'kontrolya'

  module_function

  def create!(milestone, quote)
    customer = receivable_customer(quote)
    receivable = quote.account.receivables.find_or_initialize_by(receivable_customer: customer, folio: folio(milestone, quote))
    receivable.assign_attributes(source: SOURCE, issued_on: Date.current, due_on: milestone.due_on || Date.current,
                                 total: milestone.amount, balance: milestone.amount, currency: quote.currency, status: 'open')
    new_record = receivable.new_record?
    receivable.save!
    ReceivableEvent.create!(account_id: quote.account_id, receivable: receivable, kind: 'new', amount: milestone.amount) if new_record
    receivable
  end

  def folio(milestone, quote) = "#{quote.folio}-#{milestone.position + 1}".first(60)

  def receivable_customer(quote)
    scope = quote.account.receivable_customers
    found = (quote.organization_id && scope.find_by(organization_id: quote.organization_id)) || scope.find_by(contact_id: quote.contact_id)
    return found if found

    key = quote.organization_id ? "kontrolya:org:#{quote.organization_id}" : "kontrolya:contact:#{quote.contact_id}"
    scope.create!(external_key: key, name: (quote.organization&.name || quote.contact.name).to_s.first(200),
                  contact_id: quote.contact_id, organization_id: quote.organization_id, link_status: 'linked',
                  phone: quote.contact.phone_number, email: quote.contact.email)
  end
end
