# frozen_string_literal: true

# Casos de la organización sin contacto (2026-12-07): un caso dado de alta desde la organización es de la empresa y
# todavía no tiene con quién tratarlo. Su cliente es la organización: basta con ella en lugar del contacto (también
# una oportunidad). Se antepone (prepend) a las validaciones de CaseTicket; se incluye desde CaseSurveyRequest para no
# tocar case_ticket.rb.
module CaseOrganizationClient
  # A quién avisarle: su contacto o, si es de la organización sin contacto, el contacto principal de ella.
  def notify_contact
    contact || (organization&.main_contact unless internal?)
  end

  private

  def contact_or_requester_present
    return if organization_id.present?

    super
  end

  def commercial_needs_contact
    return if organization_id.present?

    super
  end
end
