# frozen_string_literal: true

# Contactos con Clientes en «solo lo suyo» (Vendedor, Técnico, Distribuidor; 2026-12-15): los filtros tampoco traen
# contactos de otros y, si el teléfono o el correo ya es de un contacto que no ve, se le dice que lo pida a su
# Administrador sin enseñar de quién es. La ficha y lo que cuelga de ella: Access::Grant#contact_visible?.
module ContactsOwnScope
  extend ActiveSupport::Concern

  private

  def own_contacts_only(contacts)
    return contacts unless access_grant.own?(:clients)

    contacts.where(id: access_grant.contacts(Current.account.contacts).select(:id))
  end

  def contact_taken?(record)
    return false unless access_grant.own?(:clients)

    taken = %i[email phone_number].select { |field| record.errors.added?(field, :taken, value: record[field]) }
    return false if taken.empty?

    existing = Current.account.contacts.where(taken.map { |field| { field => record[field] } }.reduce { |a, b| a.or(b) })
    existing.none? { |contact| access_grant.contact_visible?(contact) }
  end
end
