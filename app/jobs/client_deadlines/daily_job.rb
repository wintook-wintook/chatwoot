# frozen_string_literal: true

# Vencimientos del cliente — cada día, en las cuentas con Obligaciones (capacidad :client_deadlines), avisa lo que
# está por vencer (ClientDeadlines::Notices: 60, 30 y 7 días antes y el día).
class ClientDeadlines::DailyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(today = Date.current)
    scope = ClientDeadline.where(expires_on: ..(today + ClientDeadlines::Notices::STEPS.max))
                          .where('notified_days IS NULL OR notified_days > 0')
    scope.distinct.pluck(:account_id).each do |id|
      account = Account.find_by(id: id)
      next unless account&.capability?(:client_deadlines)

      scope.where(account_id: id).includes(:organization, :user).find_each do |deadline|
        ClientDeadlines::Notices.new(deadline).remind!(today)
      rescue StandardError => e
        Rails.logger.error("[ClientDeadlines::DailyJob] vencimiento #{deadline.id}: #{e.message}")
      end
    end
  end
end
