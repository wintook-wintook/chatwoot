# Plan-Trabajo-Campo R4 — cada mañana genera las órdenes de los mantenimientos
# que ya están dentro de su anticipación (`lead_days`).
class MaintenancePlans::GenerateJob < ApplicationJob
  queue_as :scheduled_jobs

  # Plan-Servicio-Taller-Equipos T6 — también los que tocan por uso (km u horas estimados), lo que llegue primero.
  def perform
    plans = MaintenancePlan.due.or(MaintenancePlan.active.where.not(every_usage: nil))
    plans.includes(:account, :contact, :case_type, customer_asset: :equipment_type).find_each do |plan|
      next unless plan.account.capability?(:maintenance) # Plan-Organizador-Sectores §8: apagada no genera órdenes

      by = plan.due_by_date? ? :date : (:usage if plan.usage.due?)
      MaintenancePlans::Generator.new(plan, by: by).call if by
    rescue ActiveRecord::RecordInvalid => e
      Rails.logger.warn "[MaintenancePlan] #{plan.id}: #{e.message}"
    end
  end
end
