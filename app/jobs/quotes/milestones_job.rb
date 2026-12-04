# Plan-Organizador-Sectores F1.6 — cada mañana, los hitos de cobro «en fecha» que ya llegaron vencen (aviso al cliente
# y a Cobranza) y lo pagado en Cobranza queda pagado (Quotes::Milestones.daily; solo cuentas con «Cobro por hitos»).
class Quotes::MilestonesJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.where(id: QuoteMilestone.where(status: %w[pending due]).select(:account_id)).find_each do |account|
      Quotes::Milestones.daily(account)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn "[Quotes::MilestonesJob] #{account.id}: #{e.message}"
    end
  end
end
