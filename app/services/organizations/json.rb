# frozen_string_literal: true

# JSON de una organización para la API de Clientes (lista y ficha). Migración CRM Zeus F2: además de lo de Kontrolya,
# los campos de CRM Zeus (fiscales, crédito, estatus, subcatálogos) y, en la ficha, sus domicilios.
module Organizations::Json
  BASE = %i[id name stage kind tax_id website email_domain industry_name phone_number address owner_id custom_attributes notes
            hourly_rate payment_term_id became_prospect_at became_customer_at created_at internal_use primary_contact_id].freeze
  ZEUS = %i[key legal_name email invoice_email cfdi_use sat_payment_form charge_taxes withholds_taxes currency_id status
            suspended_on suspension_reason respect_seller].freeze
  LIST_INCLUDES = [:owner, *Organization::LOOKUP_REFERENCES].freeze

  module_function

  # contacts_count: el conteo ya calculado de la página (o nil para contarlo).
  def item(organization, contacts_count: nil)
    json = organization.slice(*BASE, *ZEUS)
    json[:credit_limit] = organization.credit_limit.to_f
    json[:owner] = named(organization.owner)
    json[:contacts_count] = contacts_count || organization.contacts.count
    Organization::LOOKUP_REFERENCES.each do |name|
      json[:"#{name}_id"] = organization[:"#{name}_id"]
      json[name] = named(organization.public_send(name))
    end
    json
  end

  def detail(organization)
    item(organization).merge(
      contacts: contacts(organization),
      events: events(organization), currency: named(organization.currency),
      created_by: named(organization.created_by), updated_by: named(organization.updated_by),
      addresses: organization.addresses.includes(city: { state: :country }).map { |a| Crm::OrganizationJson.address(a) },
      crmzeus: organization.slice(:crmzeus_id, :crmzeus_synced_at, :crmzeus_error) # CrmZeus E2: liga con CRMZeus
    )
  end

  # Sus contactos y, después, los de otras organizaciones que también trabajan con ella (con su papel), 2026-12-09.
  def contacts(organization)
    own = organization.contacts.order(:name).map { |c| c.slice(:id, :name, :email, :phone_number).merge(related: false) }
    related = organization.contact_organizations.includes(:contact).sort_by { |link| link.contact.name.to_s }.map do |link|
      link.contact.slice(:id, :name, :email, :phone_number).merge(related: true, role: link.role, link_id: link.id)
    end
    own + related
  end

  def events(organization)
    organization.events.includes(:user).order(created_at: :desc).limit(50).map do |event|
      event.slice(:id, :action, :data, :created_at).merge(user: named(event.user))
    end
  end

  def named(record)
    record && { id: record.id, name: record.name }
  end
end
