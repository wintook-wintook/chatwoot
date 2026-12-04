# frozen_string_literal: true

# Las organizaciones que alguien puede ver en Clientes: todas, o con «solo lo suyo» las que tiene a su cargo y las
# de sus contactos (lo usan la API de organizaciones y la de sus domicilios).
module Organizations::Visible
  module_function

  def scope(account, grant, user)
    organizations = account.organizations
    return organizations if grant.admin? || !grant.own?(:clients)

    contacts = grant.contacts(account.contacts).where.not(organization_id: nil)
    organizations.where(owner_id: user.id).or(organizations.where(id: contacts.select(:organization_id)))
  end
end
