# Plan-Organizador-Sectores F1.3 — cada mañana, los proyectos abiertos con presupuesto de horas: aviso al responsable
# al 80 % y al 100 % (BillableHours::ProjectBudget; solo cuentas con la capacidad «Horas cobrables»). Se puede repetir.
class BillableHours::ProjectsJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.where(id: CaseTicket.where('budget_hours > 0').select(:account_id)).find_each do |account|
      BillableHours::ProjectBudget.alert_all!(account)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn "[BillableHours::ProjectsJob] #{account.id}: #{e.message}"
    end
  end
end
