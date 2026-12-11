# frozen_string_literal: true

# Almacenamiento de la cuenta (2026-12-11) — Ajustes › Tu empresa › Almacenamiento y archivos (Administrador).
#   GET   /storage   → { used, limit, percent, level, measured_at, retention_months, retention_choices, rules }
#   PATCH /storage   (retention_months: nil | 6 | 12 | 24) «Borrar adjuntos viejos de las conversaciones»
class Api::V1::Accounts::StorageController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def show
    usage = Accounts::StorageUsage.new(Current.account)
    usage.measure! if usage.used.zero? && usage.stale?
    Accounts::StorageMeasureJob.perform_later(Current.account.id) if usage.stale?
    render json: payload(usage)
  end

  def update
    months = params[:retention_months].presence&.to_i
    months = nil unless Accounts::AttachmentRetention::MONTHS.include?(months)
    account = Current.account
    account.custom_attributes = account.custom_attributes.merge('attachment_retention_months' => months)
    account.save!
    render json: payload(Accounts::StorageUsage.new(account))
  end

  private

  def payload(usage)
    usage.payload.merge(retention_months: Accounts::AttachmentRetention.months(Current.account),
                        retention_choices: Accounts::AttachmentRetention::MONTHS,
                        rules: { chat_mb: UploadRules.max_mb(:chat), document_mb: UploadRules.max_mb(:document),
                                 field_mb: UploadRules.max_mb(:field) })
  end
end
