# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-PAGO-CLI — cada día, en las cuentas con la capacidad :client_payments, recuerda
# al cliente los pagos que vencen (ClientPayments::Notices: 3 días antes y el día).
class ClientPayments::DailyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(today = Date.current)
    scope = ClientPayment.where(status: 'pending', due_on: today..(today + ClientPayments::Notices::DAYS_BEFORE))
    scope.distinct.pluck(:account_id).each do |id|
      account = Account.find_by(id: id)
      next unless account&.capability?(:client_payments)

      scope.where(account_id: id).includes(:organization, :contact, :user).find_each do |payment|
        ClientPayments::Notices.new(payment).remind!(today)
      rescue StandardError => e
        Rails.logger.error("[ClientPayments::DailyJob] pago #{payment.id}: #{e.message}")
      end
    end
  end
end
