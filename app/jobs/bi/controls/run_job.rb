# frozen_string_literal: true

# Tablero de control — la vigilancia: cada hora revisa los indicadores con control que ya toca revisar (los «cada hora»
# cada hora, los demás una vez al día) de las cuentas con el módulo prendido. Cada uno en su propio job.
class Bi::Controls::RunJob < ApplicationJob
  queue_as :scheduled_jobs

  DAILY = 20.hours

  def perform
    BiIndicator.with_control.includes(:account).find_each do |indicator|
      next unless due?(indicator) && indicator.account.capability?(:control_board)

      Bi::Controls::CheckJob.perform_later(indicator.id)
    end
  end

  private

  def due?(indicator)
    return true if indicator.last_checked_at.nil?

    every = indicator.control.to_h['frequency'] == 'hourly' ? 55.minutes : DAILY
    indicator.last_checked_at < every.ago
  end
end
