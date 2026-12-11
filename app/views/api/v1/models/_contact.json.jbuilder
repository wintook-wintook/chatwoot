json.additional_attributes resource.additional_attributes
json.availability_status resource.availability_status
json.email resource.email
json.id resource.id
json.name resource.name
json.phone_number resource.phone_number
json.identifier resource.identifier
json.thumbnail resource.avatar_url
json.custom_attributes resource.custom_attributes
# Plan-Organizaciones O1 — la ficha la carga aparte (/organizations/:id)
json.organization_id resource.organization_id
# La lista de contactos la precarga (columna Organización con su etapa); en lo demás no se
# pide, para no hacer una consulta por contacto.
json.organization resource.organization&.slice(:id, :name, :stage) if resource.association(:organization).loaded?
# Un contacto en varias organizaciones (2026-12-09): la principal y con las que también trabaja.
json.organization_ids resource.organization_ids_all
if resource.association(:contact_organizations).loaded?
  json.related_organizations(resource.contact_organizations.map do |link|
    { id: link.id, organization_id: link.organization_id, name: link.organization&.name, role: link.role }
  end)
end
json.last_activity_at resource.last_activity_at.to_i if resource[:last_activity_at].present?
json.created_at resource.created_at.to_i if resource[:created_at].present?
# prospeccion V4: pidió no ser contactado (enlace, respuesta o a mano)
json.opted_out_at resource.opted_out_at.to_i if resource[:opted_out_at].present?
json.opted_out_source resource.opted_out_source if resource[:opted_out_at].present?
# prospeccion V7b: su correo rebotó
json.email_bounced_at resource.email_bounced_at.to_i if resource[:email_bounced_at].present?
json.email_bounce_reason resource.email_bounce_reason if resource[:email_bounced_at].present?
# we only want to output contact inbox when its /contacts endpoints
if defined?(with_contact_inboxes) && with_contact_inboxes.present?
  json.contact_inboxes do
    json.array! resource.contact_inboxes do |contact_inbox|
      json.partial! 'api/v1/models/contact_inbox', formats: [:json], resource: contact_inbox
    end
  end
end
