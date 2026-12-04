# frozen_string_literal: true

# Vencimientos del cliente (va con Obligaciones, capacidad :client_deadlines): e.firma, CSD y lo que se le vence.
# Los ve y los registra el Administrador o quien ve Servicio; con «solo lo suyo», solo los que tiene a su cargo.
#   GET    /client_deadlines            ?organization_id=  (sin él: todos, para Clientes › Obligaciones › Vencimientos)
#   POST   /client_deadlines            multipart: organization_id, kind (efirma|csd|other), label, expires_on, user_id,
#                                       certificate (.cer: la fecha, el RFC y el número se leen solos)
#   PATCH  /client_deadlines/:id        los mismos (subir el .cer nuevo al renovarla)
#   DELETE /client_deadlines/:id
class Api::V1::Accounts::ClientDeadlinesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability :client_deadlines
  before_action :require_viewer
  before_action :set_deadline, only: %i[update destroy]

  def index
    deadlines = scope.includes(:organization, :user, certificate_attachment: :blob).ordered
    deadlines = deadlines.where(organization_id: params[:organization_id]) if params[:organization_id].present?
    render json: { deadlines: deadlines.limit(1000).map { |d| deadline_json(d) } }
  end

  def create
    deadline = ClientDeadline.new(account: Current.account)
    save(deadline)
  end

  def update
    save(@deadline)
  end

  def destroy
    @deadline.destroy!
    head :no_content
  end

  private

  def save(deadline)
    deadline.assign_attributes(deadline_params)
    file = params[:certificate].presence
    deadline.assign_attributes(ClientDeadlines::Certificate.read(file).merge(kind_from_params)) if file
    deadline.save!
    deadline.certificate.attach(file) if file
    render json: { deadline: deadline_json(deadline) }
  rescue ClientDeadlines::Certificate::Invalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  # Si eligió el tipo, gana lo que eligió; si no, lo que dice el certificado.
  def kind_from_params = params[:kind].present? ? { kind: params[:kind] } : {}

  def deadline_params
    attrs = params.permit(:organization_id, :kind, :label, :expires_on, :user_id).to_h
    attrs[:user_id] = nil if attrs.key?(:user_id) && attrs[:user_id].to_s.strip.empty?
    attrs
  end

  def scope
    base = ClientDeadline.where(account_id: Current.account.id)
    own_only? ? base.where(user_id: current_user.id).or(base.where(organization_id: own_organizations)) : base
  end

  def own_organizations = Current.account.organizations.where(owner_id: current_user.id).select(:id)

  def set_deadline
    @deadline = scope.find(params[:id])
  end

  def deadline_json(deadline)
    deadline.slice(:id, :organization_id, :kind, :label, :expires_on, :rfc, :serial, :user_id, :notified_days)
            .merge(name: deadline.name, state: deadline.state, days_left: deadline.days_left,
                   organization: deadline.organization&.name, user: deadline.owner&.name,
                   certificate: certificate_json(deadline))
  end

  def certificate_json(deadline)
    return unless deadline.certificate.attached?

    { name: deadline.certificate.filename.to_s,
      url: Rails.application.routes.url_helpers.rails_blob_path(deadline.certificate, only_path: true) }
  end

  def own_only? = access_grant.own?('service') && !access_grant.admin?

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('service')
  end
end
