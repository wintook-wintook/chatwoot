# frozen_string_literal: true

# Ventas › Control de viáticos (capacidad :travel_expenses).
#   GET    /travel_expenses?status=&user_id=|contact_id=&from=&to=&category=   la lista (cada quien ve lo suyo; capturista y
#                                                                             quien aprueba, todo)
#   POST   /travel_expenses                 multipart: user_id|contact_id, spent_on, category, amount, invoice, note,
#                                           customer_asset_id, organization_id, receipt (foto o PDF del ticket)
#   PATCH  /travel_expenses/:id · DELETE   solo «por revisar» y quien lo registró (o quien aprueba)
#   POST   /travel_expenses/review          { ids: [], decision: approve|reject, reason }    quien aprueba
#   POST   /travel_expenses/reimburse       { user_id|contact_id }                           quien aprueba
#   GET    /travel_expenses/people          a nombre de quién (usuarios y choferes de tu empresa)
#   GET    /travel_expenses/balances        por reembolsar y anticipos abiertos
#   GET    /travel_expenses/report?from=&to=
#   POST   /travel_expenses/advances · POST /travel_expenses/advances/:id/settle            quien aprueba
class Api::V1::Accounts::TravelExpensesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability :travel_expenses

  FIELDS = %i[spent_on category amount invoice note customer_asset_id organization_id].freeze

  before_action :set_expense, only: %i[update destroy]
  before_action :require_approver, only: %i[review reimburse balances advances settle]

  def index
    scope = visible.includes(:user, :contact, :customer_asset, :organization, receipt_attachment: :blob)
    scope = filter(scope).order(spent_on: :desc, id: :desc).limit(300)
    render json: { expenses: scope.map { |e| expense_json(e) }, total: scope.sum(:amount).to_f,
                   can_capture: capturer?, can_approve: approver? }
  end

  def create
    expense = Current.account.travel_expenses.new(expense_params.merge(person_params).merge(recorded_by: current_user))
    return render_access_denied unless own?(expense) || capturer?

    expense.receipt.attach(params[:receipt]) if params[:receipt].present?
    expense.save!
    TravelExpenses::Ledger.assign_advance!(expense)
    render json: { expense: expense_json(expense.reload) }
  end

  def update
    @expense.update!(expense_params)
    @expense.receipt.attach(params[:receipt]) if params[:receipt].present?
    TravelExpenses::Ledger.assign_advance!(@expense)
    render json: { expense: expense_json(@expense.reload) }
  end

  def destroy
    @expense.destroy!
    head :ok
  end

  def review
    approve = params[:decision] == 'approve'
    reason = params[:reason].to_s.strip.first(300).presence
    return render json: { error: I18n.t('travel_expenses.reject_reason') }, status: :unprocessable_entity if !approve && reason.blank?

    pending = Current.account.travel_expenses.where(id: Array(params[:ids]), status: 'pending')
    pending.update_all(status: approve ? 'approved' : 'rejected', reject_reason: approve ? nil : reason, # rubocop:disable Rails/SkipsModelValidations
                       reviewed_by_id: current_user.id, reviewed_at: Time.current)
    head :ok
  end

  def reimburse
    TravelExpenses::Ledger.reimburse!(Current.account, person_params, by: current_user)
    render json: TravelExpenses::Ledger.balances(Current.account)
  end

  def balances
    render json: TravelExpenses::Ledger.balances(Current.account)
  end

  def advances
    advance = Current.account.travel_advances.create!(advance_params.merge(person_params).merge(created_by: current_user))
    Current.account.travel_expenses.where(travel_advance_id: nil).find_each { |e| TravelExpenses::Ledger.assign_advance!(e) }
    render json: { advance: TravelExpenses::Ledger.advance_json(advance) }
  end

  def settle
    TravelExpenses::Ledger.settle!(Current.account.travel_advances.open.find(params[:id]), by: current_user)
    render json: TravelExpenses::Ledger.balances(Current.account)
  end

  def people
    users = Current.account.users.order(:name).map { |u| { user_id: u.id, name: u.name } }
    drivers = Current.account.contacts.where(organization_id: Current.account.internal_org_ids.presence || [0])
                     .order(:name).map { |c| { contact_id: c.id, name: c.name } }
    render json: { users: capturer? ? users : users.select { |u| u[:user_id] == current_user.id }, drivers: capturer? ? drivers : [],
                   vehicles: vehicles }
  end

  def report
    from = parse_date(params[:from]) || Date.current.beginning_of_month
    to = parse_date(params[:to]) || Date.current
    scope_ok = approver? || capturer?
    return render_access_denied unless scope_ok

    render json: TravelExpenses::Report.new(Current.account, from: from, to: to).call
  end

  private

  # Los vehículos de tu empresa (uso interno) para cargar el gasto al camión; trae su chofer habitual.
  def vehicles
    Current.account.customer_assets.where(organization_id: Current.account.internal_org_ids.presence || [0])
           .includes(:equipment_type).order(:id)
           .map { |a| { id: a.id, name: a.display_name, default_driver_id: a.default_driver_id } }
  end

  def capturer? = access_grant.can?(:capture_expenses)
  def approver? = access_grant.can?(:approve_expenses)

  def own?(expense) = expense.user_id == current_user.id && expense.contact_id.blank?

  def visible
    scope = Current.account.travel_expenses
    capturer? || approver? ? scope : scope.where(user_id: current_user.id)
  end

  def filter(scope)
    scope = scope.where(status: params[:status]) if TravelExpense::STATUSES.include?(params[:status])
    scope = scope.where(category: params[:category]) if TravelExpense::CATEGORIES.include?(params[:category])
    scope = scope.where(user_id: params[:user_id]) if params[:user_id].present?
    scope = scope.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    by_dates(scope)
  end

  def by_dates(scope)
    from = parse_date(params[:from])
    to = parse_date(params[:to])
    scope = scope.where(spent_on: from..) if from
    to ? scope.where(spent_on: ..to) : scope
  end

  def set_expense
    @expense = visible.find(params[:id])
    allowed = @expense.editable? && (@expense.recorded_by_id == current_user.id || approver?)
    render_access_denied unless allowed
  end

  def require_approver
    render_access_denied unless approver?
  end

  def expense_params = params.permit(*FIELDS)
  def advance_params = params.permit(:amount, :purpose, :starts_on, :ends_on, :note)

  def person_params
    return { user_id: params[:user_id].to_i, contact_id: nil } if params[:user_id].present?
    return { user_id: nil, contact_id: params[:contact_id].to_i } if params[:contact_id].present?

    { user_id: current_user.id, contact_id: nil }
  end

  def parse_date(value)
    Date.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def expense_json(expense)
    { id: expense.id, person: expense.person_name, user_id: expense.user_id, contact_id: expense.contact_id,
      spent_on: expense.spent_on, category: expense.category, amount: expense.amount.to_f, currency: expense.currency,
      invoice: expense.invoice, note: expense.note, status: expense.status, reject_reason: expense.reject_reason,
      asset: expense.customer_asset&.display_name, customer_asset_id: expense.customer_asset_id,
      organization: expense.organization&.name, organization_id: expense.organization_id,
      advance_id: expense.travel_advance_id, recorded_by_id: expense.recorded_by_id,
      receipt_url: expense.receipt.attached? ? url_for(expense.receipt) : nil }
  end
end
