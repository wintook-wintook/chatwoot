# frozen_string_literal: true

# Expediente del cliente — «Mis documentos» del portal (/cliente/:token): lo que el cliente subió (en sus tareas, en su
# portal o por sus conversaciones) y lo que le compartimos (visible_to_client), de su organización, sus contactos y
# sus casos.
module ClientFiles::Portal
  LIMIT = 100

  module_function

  def for(link)
    mine = link.account.client_files
    ids = if link.organization
            mine.where(organization_id: link.organization_id).or(mine.where(contact_id: link.people.select(:id)))
                .or(mine.where(case_ticket_id: link.cases.select(:id)))
          else
            mine.where(contact_id: link.contact_id).or(mine.where(case_ticket_id: link.cases.select(:id)))
          end
    mine.for_portal.where(id: ids.select(:id)).includes(:blob, :case_ticket, :category).recent_first.limit(LIMIT)
  end

  # Lo que sube en «Mis documentos»: de quien firma y de su organización.
  def upload(link, person, io)
    target = { contact: person || link.contact || link.people.first, organization: link.organization }
    ClientFiles::Upload.new(account: link.account, io: io, target: target, contact: person).call
  end
end
