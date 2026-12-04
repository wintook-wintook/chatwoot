# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-PAGO-CLI — pagos que el cliente debe hacer (con la capacidad :client_payments).
# Los ve y los registra el Administrador o quien ve Servicio; con «solo lo suyo», solo los que tiene a su cargo.
#   GET    /client_payments           ?status=pending|reported|confirmed|overdue|open&organization_id=&contact_id=
#   POST   /client_payments           multipart: concept, amount, currency, due_on, note, user_id, organization_id |
#                                     contact_id, attachment (lo que le compartimos)
#   PATCH  /client_payments/:id       los mismos (y status: cancelled para cancelarlo)
#   DELETE /client_payments/:id
#   POST   /client_payments/:id/confirm   el comprobante está bien
#   POST   /client_payments/:id/return    { reason } se lo regresamos (vuelve a pendiente)
class Api::V1::Accounts::ClientPaymentsController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer
  before_action :set_payment, only: %i[update destroy confirm return_payment]

  def index
    payments = filtered(scope).includes(:organization, :contact, :user, :confirmed_by, attachment_attachment: :blob,
                                                                                       proof_attachment: :blob)
    render json: { payments: payments.ordered.limit(500).map { |p| payment_json(p) }, counts: counts }
  end

  def create
    payment = ClientPayment.new(payment_params.merge(account: Current.account, status: 'pending'))
    payment.user_id ||= current_user.id
    payment.save!
    payment.attachment.attach(params[:attachment]) if params[:attachment].present?
    render json: { payment: payment_json(payment) }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  def update
    @payment.update!(update_params)
    @payment.attachment.attach(params[:attachment]) if params[:attachment].present?
    render json: { payment: payment_json(@payment) }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  def destroy
    @payment.destroy!
    head :no_content
  end

  def confirm
    @payment.confirm!(current_user)
    render json: { payment: payment_json(@payment) }
  end

  def return_payment
    @payment.return!(params[:reason])
    render json: { payment: payment_json(@payment) }
  end

  private

  def scope
    base = ClientPayment.where(account_id: Current.account.id)
    own_only? ? base.where(user_id: current_user.id) : base
  end

  def filtered(payments)
    if params[:organization_id].present? || params[:contact_id].present?
      payments = payments.merge(ClientPayment.for_client(Current.account, organization_id: params[:organization_id],
                                                                          contact_id: params[:contact_id]))
    end
    by_status(payments, params[:status].to_s)
  end

  def by_status(payments, status, today = Date.current)
    case status
    when 'overdue' then payments.where(status: 'pending').where('due_on < ?', today)
    when 'pending' then payments.where(status: 'pending').where('due_on >= ?', today)
    when 'open' then payments.open
    when *ClientPayment::STATUSES then payments.where(status: status)
    else payments
    end
  end

  def counts
    %w[pending overdue reported confirmed].index_with { |s| by_status(scope, s).count }
  end

  def set_payment
    @payment = scope.find(params[:id])
  end

  def payment_params
    attrs = params.permit(:concept, :amount, :currency, :due_on, :note, :user_id, :organization_id, :contact_id).to_h
    attrs[:currency] = attrs[:currency].to_s.upcase.presence || 'MXN' if attrs.key?(:currency)
    attrs[:amount] = nil if attrs.key?(:amount) && attrs[:amount].to_s.strip.empty?
    attrs
  end

  # Cancelar; y si cambia la fecha límite, los recordatorios vuelven a empezar.
  def update_params
    attrs = payment_params
    attrs[:status] = 'cancelled' if params[:status] == 'cancelled'
    attrs[:reminded_on] = nil if attrs.key?(:due_on) && attrs[:due_on].to_s != @payment.due_on.to_s
    attrs
  end

  def payment_json(payment)
    payment.slice(:id, :concept, :currency, :due_on, :status, :note, :organization_id, :contact_id, :user_id,
                  :reported_at, :confirmed_at, :reminded_on)
           .merge(amount: payment.amount&.to_f, state: payment.state, client: payment.client_name, user: payment.user&.name,
                  confirmed_by: payment.confirmed_by&.name, attachment: file_json(payment.attachment), proof: file_json(payment.proof))
  end

  def file_json(file)
    return unless file.attached?

    { name: file.filename.to_s, url: Rails.application.routes.url_helpers.rails_blob_path(file, only_path: true) }
  end

  def own_only? = access_grant.own?('service') && !access_grant.admin?

  def require_capability
    render_access_denied unless Current.account.capability?(:client_payments)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('service')
  end
end
