# frozen_string_literal: true

# Plan-Organizador-Sectores F2 — cada día, en las cuentas con la capacidad prendida:
#   :obligations       genera las obligaciones del mes y avisa al responsable 3 días antes (Obligations::*)
#   :client_documents  pide al cliente los documentos del mes (DocumentRequests::Generator)
class Obligations::DailyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    period = Obligations::Calendar.period_of(Date.current)
    account_ids.each do |id|
      account = Account.find_by(id: id)
      next unless account

      run(account, period)
    rescue StandardError => e
      Rails.logger.error("[Obligations::DailyJob] cuenta #{id}: #{e.message}")
    end
  end

  private

  def account_ids
    (ObligationAssignment.active.distinct.pluck(:account_id) + DocumentRequest.active.distinct.pluck(:account_id)).uniq
  end

  def run(account, period)
    if account.capability?(:obligations)
      Obligations::Calendar.new(account).generate!(period)
      Obligations::Reminders.new(account).call
    end
    DocumentRequests::Generator.new(account).call(period) if account.capability?(:client_documents)
  end
end
