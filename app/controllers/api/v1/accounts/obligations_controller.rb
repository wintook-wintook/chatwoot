# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — calendario de obligaciones (con la capacidad :obligations).
#   Catálogos › Obligaciones (tipos; escribir solo Administrador)
#     GET    /obligations/types                 { types: [...], presets: [...] }
#     POST   /obligations/types                 { name, frequency, due_day, due_month }
#     PATCH  /obligations/types/:id             · DELETE /obligations/types/:id
#     POST   /obligations/presets               { keys: [...] } agrega las de México que falten
#   A quién se le atiende (Administrador o quien ve Servicio completo)
#     GET    /obligations/assignments           ?organization_id= | ?contact_id=
#     POST   /obligations/assignments           { obligation_type_ids: [], organization_ids: [], contact_ids: [], user_id }
#     PATCH  /obligations/assignments/:id       { user_id, active } · DELETE /obligations/assignments/:id
#   Tablero del mes (quien ve Servicio; con «solo lo suyo», solo lo que tiene a su cargo)
#     GET    /obligations/board                 ?period=YYYY-MM&user_id=
#     PATCH  /obligations/:id                   { status: pending | done | not_applicable, note }
class Api::V1::Accounts::ObligationsController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer
  before_action :require_admin, only: %i[create_type update_type destroy_type add_presets]
  before_action :require_manager, only: %i[create_assignments update_assignment destroy_assignment]

  def types
    render json: { types: type_scope.ordered.map { |t| type_json(t) }, presets: Obligations::Presets.all(Current.account) }
  end

  def create_type
    type = type_scope.create!(type_params.merge(position: type_scope.maximum(:position).to_i + 1))
    render json: { type: type_json(type) }
  end

  def update_type
    type = type_scope.find(params[:id])
    type.update!(type_params)
    render json: { type: type_json(type) }
  end

  def destroy_type
    type_scope.find(params[:id]).destroy!
    head :no_content
  end

  def add_presets
    Obligations::Presets.add!(Current.account, Array(params[:keys]).map(&:to_s))
    types
  end

  def assignments
    scope = assignment_scope.includes(:obligation_type, :user, :organization, :contact)
    scope = scope.where(organization_id: params[:organization_id]) if params[:organization_id].present?
    scope = scope.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    render json: { assignments: scope.order(:id).map { |a| assignment_json(a) } }
  end

  def create_assignments
    created = clients.product(types_for_assignment).filter_map { |(kind, id), type| assign!(kind, id, type) }
    render json: { assignments: created.map { |a| assignment_json(a) } }
  end

  def update_assignment
    assignment = assignment_scope.find(params[:id])
    assignment.update!(params.permit(:user_id, :active).to_h)
    render json: { assignment: assignment_json(assignment) }
  end

  def destroy_assignment
    assignment_scope.find(params[:id]).destroy!
    head :no_content
  end

  def board
    render json: Obligations::Calendar.new(Current.account).board(period, user_id: board_user_id)
  end

  def update
    row = ClientObligation.where(account_id: Current.account.id).find(params[:id])
    return render_access_denied unless can_mark?(row)

    status = params[:status].to_s
    return render json: { error: 'status' }, status: :unprocessable_entity unless ClientObligation::STATUSES.include?(status)

    row.mark!(status, current_user, note: note_param)
    render json: { cell: Obligations::Calendar.new(Current.account).cell(row.reload) }
  end

  private

  def note_param = params.key?(:note) ? params[:note].to_s.first(250) : nil

  # Con «solo lo suyo», solo las que tiene a su cargo.
  def can_mark?(row)
    access_grant.admin? || !access_grant.own?('service') || row.obligation_assignment.user_id == current_user.id
  end

  def type_scope = ObligationType.where(account_id: Current.account.id)

  def assignment_scope = ObligationAssignment.where(account_id: Current.account.id)

  def type_params
    params.permit(:name, :frequency, :due_day, :due_month, :active).to_h
  end

  def period
    value = params[:period].to_s
    value.match?(/\A\d{4}-\d{2}\z/) ? value : Obligations::Calendar.period_of(Date.current)
  end

  def board_user_id
    return current_user.id if access_grant.own?('service') && !access_grant.admin?

    params[:user_id].presence&.to_i
  end

  def clients
    Array(params[:organization_ids]).map { |id| [:organization_id, id.to_i] } + Array(params[:contact_ids]).map { |id| [:contact_id, id.to_i] }
  end

  def types_for_assignment
    type_scope.where(id: Array(params[:obligation_type_ids]))
  end

  def assign!(kind, id, type)
    existing = assignment_scope.find_by({ kind => id }.merge(obligation_type_id: type.id))
    return existing.tap { |a| a.update!(active: true, user_id: params[:user_id].presence || a.user_id) } if existing

    assignment_scope.create!({ kind => id }.merge(obligation_type: type, user_id: params[:user_id].presence))
  end

  def type_json(type)
    type.slice(:id, :name, :frequency, :due_day, :due_month, :preset, :active, :position)
        .merge(clients: type.obligation_assignments.active.count)
  end

  def assignment_json(assignment)
    { id: assignment.id, obligation_type_id: assignment.obligation_type_id, obligation: assignment.obligation_type.name,
      organization_id: assignment.organization_id, contact_id: assignment.contact_id, client: assignment.client_name,
      user_id: assignment.user_id, user: assignment.user&.name, active: assignment.active }
  end

  def require_capability
    render_access_denied unless Current.account.capability?(:obligations)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('service')
  end

  def require_manager
    render_access_denied unless access_grant.admin? || (access_grant.allowed?('service') && !access_grant.own?('service'))
  end

  def require_admin
    render_access_denied unless access_grant.admin?
  end
end
