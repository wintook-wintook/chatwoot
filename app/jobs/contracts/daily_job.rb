# Plan-Organizador-Sectores F1.1/F1.2 — cada mañana, por contrato activo: los avisos de renovación
# (Contracts::Renewals, capacidad :renewals) y los de lo incluido al 80 % y al 100 % (Contracts::Included,
# capacidad :included). Las dos cosas se pueden repetir sin duplicar.
class Contracts::DailyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(today = Date.current)
    caps = Hash.new { |h, account| h[account.id] = { renewals: account.capability?(:renewals), included: account.capability?(:included) } }
    Contract.active.includes(:account, :contract_type, :contact).find_each do |contract|
      on = caps[contract.account]
      Contracts::Renewals.new(contract, today).call if on[:renewals]
      Contracts::Included.new(contract, today).alert! if on[:included]
    rescue ActiveRecord::ActiveRecordError, Quotes::Builder::Error => e
      Rails.logger.warn "[Contracts::DailyJob] #{contract.id}: #{e.message}"
    end
  end
end
