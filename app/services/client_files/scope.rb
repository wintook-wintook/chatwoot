# frozen_string_literal: true

# Expediente del cliente — qué archivos ve quien pregunta, igual que en la pantalla: los de los casos que ve y, sin caso,
# los de los contactos y organizaciones que ve (Clientes, con «solo lo suyo»). Y de quién: un caso, un contacto (con
# los de sus casos) o una organización (con los de sus contactos y sus casos).
class ClientFiles::Scope
  def initialize(account, grant)
    @account = account
    @grant = grant
  end

  def visible = visible_in(@account.client_files.shown)

  # Los que se quitaron del expediente (la revisión de soporte dice que se quitó, no que no existe).
  def removed = visible_in(@account.client_files.where.not(hidden_at: nil))

  def visible_in(files)
    return files if @grant.admin?

    cases = @grant.case_tickets(@account.case_tickets).select(:id)
    with_case = files.where(case_ticket_id: cases)
    return with_case unless @grant.allowed?(:clients)

    loose = files.where(case_ticket_id: nil)
    with_case.or(loose.where(contact_id: contacts.select(:id))).or(loose.where(contact_id: nil, organization_id: organizations.select(:id)))
  end

  def for_case(ticket) = visible.where(case_ticket_id: ticket.id)

  def for_contact(contact)
    visible.where(id: @account.client_files.where(contact_id: contact.id)
                              .or(@account.client_files.where(case_ticket_id: @account.case_tickets.where(contact_id: contact.id).select(:id)))
                              .select(:id))
  end

  def for_organization(org)
    people = org.contacts.select(:id)
    related = ContactOrganization.where(organization_id: org.id).select(:contact_id)
    cases = @account.case_tickets.where(organization_id: org.id).or(@account.case_tickets.where(contact_id: people)).select(:id)
    mine = @account.client_files
    ids = mine.where(organization_id: org.id).or(mine.where(contact_id: people)).or(mine.where(contact_id: related))
              .or(mine.where(case_ticket_id: cases))
    visible.where(id: ids.select(:id))
  end

  def contacts
    @grant.allowed?(:clients) ? @grant.contacts(@account.contacts) : @account.contacts.none
  end

  def organizations
    return @account.organizations.none unless @grant.allowed?(:clients)
    return @account.organizations unless @grant.own?(:clients)

    visible_orgs = contacts.where.not(organization_id: nil).select(:organization_id)
    @account.organizations.where(owner_id: @grant.user_id).or(@account.organizations.where(id: visible_orgs))
  end
end
