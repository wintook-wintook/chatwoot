# frozen_string_literal: true

# Tablero de control (BI0) — las fotos diarias de las métricas de foto (embudo abierto, cartera, tareas vencidas,
# listas del «quién»…), con la vista del Administrador (toda la empresa). Con ellas el tablero compara contra el pasado
# y dibuja la tendencia de lo que antes solo tenía «la foto de hoy». Una por métrica y día (se reescribe el mismo día).
module Bi::Snapshots
  module_function

  def take!(account, day: Date.current)
    ctx = Bi::Context.new(account: account, user: account.administrators.first, grant: Access::Grant.new(nil, nil))
    Bi::Catalog.all.reject(&:flow?).select { |metric| metric.available?(ctx) }.each do |metric|
      take_one!(ctx, metric, day)
    end
  end

  def take_one!(ctx, metric, day)
    result = metric.dataset_class.new(ctx).measure(metric, day.all_day, {}).to_h
    data = { 'value' => result[:value], 'by_currency' => result[:by_currency] }.compact
    row = { account_id: ctx.account.id, metric: metric.key, taken_on: day, data: data, created_at: Time.current }
    BiSnapshot.upsert(row, unique_by: %i[account_id metric taken_on]) # rubocop:disable Rails/SkipsModelValidations
  rescue StandardError => e
    Rails.logger.warn("[Bi::Snapshots] #{ctx.account.id} #{metric.key}: #{e.class}: #{e.message}")
  end

  # Las cuentas que lo usan: con el módulo prendido o con algún tablero.
  def accounts
    Account.where(id: BiDashboard.select(:account_id)).find_each.select { |account| account.capability?(:control_board) }
  end
end
