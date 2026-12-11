# frozen_string_literal: true

# Plan-Encuestas — una vez al día: las encuestas de «antes de renovar» (contratos que vencen en N días) y las
# invitaciones viejas sin contestar se marcan vencidas.
class Surveys::DailyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    renewals
    SurveyInvitation.where(status: %i[sent pending scheduled]).where(expires_at: ...Time.current).update_all(status: :expired) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def renewals
    SurveyTrigger.active.where(event: 'contract_renewal').includes(:account).find_each do |trigger|
      next unless trigger.account.capability?(:surveys)

      day = Time.current.to_date + trigger.condition(:days_before).to_i.days
      Contract.active.where(account_id: trigger.account_id, ends_on: day).find_each do |contract|
        Surveys::Triggers.fire(:contract_renewal, contract)
      end
    end
  end
end
