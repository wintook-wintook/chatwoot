# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-DOCS-MES — documentos que el cliente manda (con la capacidad :client_documents).
#   GET    /document_requests            ?organization_id= | ?contact_id=
#   POST   /document_requests            { organization_id | contact_id, name, description, frequency, day, user_id }
#   PATCH  /document_requests/:id        · DELETE /document_requests/:id
#   GET    /document_requests/status     ?period=YYYY-MM → qué mandó y qué falta, por cliente
#   POST   /document_requests/ask        pedir ya los del mes (lo mismo que hace el proceso diario)
class Api::V1::Accounts::DocumentRequestsController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer
  before_action :require_manager, except: %i[index status]

  def index
    scope = request_scope.includes(:organization, :contact, :user)
    scope = scope.where(organization_id: params[:organization_id]) if params[:organization_id].present?
    scope = scope.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    render json: { requests: scope.order(:id).map { |r| request_json(r) } }
  end

  def create
    record = request_scope.create!(request_params)
    render json: { request: request_json(record) }
  end

  def update
    record = request_scope.find(params[:id])
    record.update!(request_params)
    render json: { request: request_json(record) }
  end

  def destroy
    request_scope.find(params[:id]).destroy!
    head :no_content
  end

  def status
    render json: { period: period, clients: DocumentRequests::Status.new(Current.account).call(period) }
  end

  def ask
    cases = DocumentRequests::Generator.new(Current.account, user: current_user).call(Obligations::Calendar.period_of(Date.current))
    render json: { cases: cases.size }
  end

  private

  def request_scope = DocumentRequest.where(account_id: Current.account.id)

  def request_params
    data = params.permit(:organization_id, :contact_id, :name, :description, :frequency, :day, :user_id, :active).to_h
    data['organization_id'] = Current.account.organizations.where(id: data['organization_id']).pick(:id) if data.key?('organization_id')
    data['contact_id'] = Current.account.contacts.where(id: data['contact_id']).pick(:id) if data.key?('contact_id')
    data
  end

  def period
    value = params[:period].to_s
    value.match?(/\A\d{4}-\d{2}\z/) ? value : Obligations::Calendar.period_of(Date.current)
  end

  def request_json(record)
    record.slice(:id, :organization_id, :contact_id, :name, :description, :frequency, :day, :user_id, :last_period, :active)
          .merge(client: record.client_name, contact: record.contact&.name, user: record.user&.name)
  end

  def require_capability
    render_access_denied unless Current.account.capability?(:client_documents)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('service')
  end

  def require_manager
    render_access_denied unless access_grant.admin? || (access_grant.allowed?('service') && !access_grant.own?('service'))
  end
end
