# frozen_string_literal: true

# Seguimiento IA — cada minuto (config/schedule.yml): los seguimientos a los que ya les toca
# escribirle al cliente.
# 2026-12-16: los de cuentas sin el módulo «Agentes de IA» se saltan (esperan, siguen «active»): así no ocupan
# el lugar de los demás en el tope de 200 y salen solos en cuanto se prende el módulo.
class AiFollowUps::DueJob < ApplicationJob
  queue_as :scheduled_jobs

  LIMIT = 200

  def perform
    module_on = Hash.new { |memo, account_id| memo[account_id] = Account.find_by(id: account_id)&.capability?(:ai_agents) }
    ids = AiFollowUp.due.order(:next_run_at).pluck(:id, :account_id).filter_map { |id, account_id| id if module_on[account_id] }
    ids.first(LIMIT).each { |id| AiFollowUps::RunJob.perform_later(id, 'scheduled') }
  end
end
