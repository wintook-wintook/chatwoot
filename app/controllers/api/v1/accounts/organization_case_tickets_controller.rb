# frozen_string_literal: true

# Casos de la organización sin contacto (2026-12-07): el alta de un caso que es de la empresa y todavía no tiene con
# quién tratarlo. Es el mismo alta que «+ caso» (CaseTicketsController#create, cuyos ayudantes hereda) sin contacto;
# el contacto se liga después con «Ligar a un cliente».
#
#   POST /api/v1/accounts/:account_id/organizations/:id/case_tickets   { case_ticket: { case_type_id, title, … } }
class Api::V1::Accounts::OrganizationCaseTicketsController < Api::V1::Accounts::CaseTicketsController
  def create
    organization = Organizations::Visible.scope(Current.account, access_grant, Current.user).find(params[:id])
    return unless allowed_to_create?

    custom = custom_fields_or_render_error
    return if performed?

    ticket = create_ticket(organization, custom)
    notify_assignee(ticket)
    render json: { case_ticket: ticket_json(ticket) }, status: :created
  rescue ActiveRecord::RecordNotFound => e
    render json: { error: e.message }, status: :not_found
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages }, status: :unprocessable_entity
  end

  private

  # Como el alta de siempre: poder escribir en la clase del tipo y asignar a otro solo con «Reasignar».
  def allowed_to_create?
    case_type = Current.account.case_types.find_by(id: ticket_params[:case_type_id])
    return render_access_denied && false unless case_class_writable?(case_type)
    return render_reassign_denied && false unless create_assignee_id.to_i == current_user.id || access_grant.can?(:reassign)

    true
  end

  def create_ticket(organization, custom)
    Cases::OrchestratorService.new(account: Current.account, contact: nil, conversation: nil).create_for_manual(
      **ticket_params.to_h.symbolize_keys.slice(:case_type_id, :title, :priority, :description, :ticket_kind, :impact, :urgency,
                                                :affected_service_id, :category_id, :team_id),
      custom_attributes: custom, assignee_id: create_assignee_id, organization: organization,
      commercial: commercial_params.to_h, work_order: work_order_params.to_h, project: project_params.to_h
    )
  end
end
