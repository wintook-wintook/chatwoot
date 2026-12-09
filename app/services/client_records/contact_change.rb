# frozen_string_literal: true

# Registros de la organización sin contacto (2026-12-07): cambiar el contacto de un equipo o contrato. Puede ser uno de
# la organización del registro o «ninguno» (si el registro es de una organización). Sin organización, cualquier
# contacto de la cuenta (como antes).
#
#   ClientRecords::ContactChange.new(record, raw_id).call → { contact_id: 12 } | { contact_id: nil } | nil (no se puede)
class ClientRecords::ContactChange
  def initialize(record, raw_id)
    @record = record
    @id = raw_id.presence
  end

  def call
    return(@record.organization_id ? { contact_id: nil } : nil) if @id.nil?

    contact = @record.account.contacts.find_by(id: @id)
    return nil unless contact
    return nil if @record.organization_id && !contact.works_with?(@record.organization_id) # también con las que trabaja

    { contact_id: contact.id }
  end
end
