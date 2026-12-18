# frozen_string_literal: true

# Tablero de control — lo que se mide del piloto (Plan-Informes-BI BI1a) y «Lo que pediste y no hay» de todas las
# cuentas, para el Súper Administrador › Constructor:
#   · por cuenta con tableros: aperturas por semana (promedio de las últimas 4), rojos y cuántos terminaron en una
#     acción, propuestas aprobadas de las decididas, y preguntas a Dali que no estaban (bi_requests);
#   · las preguntas sin dato juntas por tema (CrmBuilder::Requests), con su caso B, C o D.
class Bi::PilotReport
  def initialize(since: nil)
    @since = since
  end

  def call
    { accounts: accounts, requests: requests }
  end

  private

  def accounts
    Account.where(id: BiDashboard.select(:account_id)).map { |account| account_row(account) }.sort_by { |r| -r[:opens_week] }
  end

  def account_row(account)
    boards = account.bi_dashboards.to_a
    { id: account.id, name: account.name, boards: boards.size, indicators: account.bi_indicators.count,
      opens_week: opens_per_week(boards), gaps: in_range(account.bi_requests).count }.merge(actions(account))
  end

  # Promedio de aperturas de las últimas 4 semanas con datos.
  def opens_per_week(boards)
    weeks = boards.flat_map { |b| b.stats.to_h.fetch('opens', {}).to_a }.group_by(&:first).transform_values { |l| l.sum(&:last) }
    recent = weeks.sort.last(4).map(&:last)
    recent.empty? ? 0 : (recent.sum.to_f / recent.size).round(1)
  end

  def actions(account)
    checks = in_range(BiIndicatorCheck.where(account_id: account.id, color: 'red'))
    decided = in_range(account.bi_interventions).where(status: %w[done rejected], action: 'task')
    { reds: checks.count, reds_with_action: checks.where(fired: true).count,
      proposals_approved: decided.where(status: 'done').count, proposals_decided: decided.count }
  end

  def requests
    entries = in_range(BiRequest.includes(:account)).map do |r|
      { text: "[#{r.case_kind}] #{r.question}", account_id: r.account_id, account_name: r.account&.name, at: r.created_at }
    end
    CrmBuilder::Requests.group(entries)
  end

  def in_range(scope) = @since ? scope.where(created_at: @since..) : scope
end
