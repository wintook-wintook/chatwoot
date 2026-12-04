# frozen_string_literal: true

# «Comprometido por tipo de oportunidad» (Dinero en juego, 2026-12-04): por tipo y moneda, lo abierto, lo
# comprometido por el cliente partido por la fecha que prometió (vencido · esta semana · resto del mes · después;
# sin fecha cuenta en «después»; ninguna cae en dos) y lo probable (lo no comprometido, ponderado).
# Requiere `open_scope` y `account` del builder (con sus filtros y sin Uso interno).
module V2::Reports::Cases::PipelineCommittedByType
  COMMITTED = 'case_tickets.committed_at IS NOT NULL'

  private

  def committed_by_type
    rows = open_scope.group('case_tickets.case_type_id', 'case_tickets.currency').pluck(*committed_columns)
    names = account.case_types.where(id: rows.map(&:first).uniq).pluck(:id, :name).to_h
    rows.map { |row| committed_row(row, names) }
        .sort_by { |r| [-r[:committed_amount], r[:case_type_name].to_s] }
  end

  def committed_columns
    today = Time.zone.today
    week_end = today.end_of_week
    month_end = [today.end_of_month, week_end].max
    ['case_tickets.case_type_id', 'case_tickets.currency', Arel.sql('COUNT(*)'), Arel.sql(sum_sql),
     Arel.sql("COUNT(*) FILTER (WHERE #{COMMITTED})"), Arel.sql(sum_sql(COMMITTED)),
     Arel.sql(sum_sql("#{COMMITTED} AND case_tickets.expected_close_at < '#{today}'")),
     Arel.sql(sum_sql("#{COMMITTED} AND case_tickets.expected_close_at BETWEEN '#{today}' AND '#{week_end}'")),
     Arel.sql(sum_sql("#{COMMITTED} AND case_tickets.expected_close_at > '#{week_end}' AND " \
                      "case_tickets.expected_close_at <= '#{month_end}'")),
     Arel.sql(sum_sql("#{COMMITTED} AND (case_tickets.expected_close_at IS NULL OR " \
                      "case_tickets.expected_close_at > '#{month_end}')")),
     Arel.sql('COALESCE(SUM(case_tickets.amount * COALESCE(case_tickets.probability, 0) / 100.0) ' \
              'FILTER (WHERE case_tickets.committed_at IS NULL), 0)')]
  end

  def sum_sql(condition = nil)
    condition ? "COALESCE(SUM(case_tickets.amount) FILTER (WHERE #{condition}), 0)" : 'COALESCE(SUM(case_tickets.amount), 0)'
  end

  def committed_row(row, names)
    type_id, currency, open_count, open_amount, committed_count, committed, overdue, week, month, later, probable = row
    { case_type_id: type_id, case_type_name: names[type_id], currency: currency, open_count: open_count,
      open_amount: open_amount.to_f.round(2), committed_count: committed_count, committed_amount: committed.to_f.round(2),
      overdue: overdue.to_f.round(2), this_week: week.to_f.round(2), rest_of_month: month.to_f.round(2),
      later: later.to_f.round(2), probable: probable.to_f.round(2),
      committed_percent: open_amount.to_f.positive? ? (committed.to_f * 100 / open_amount.to_f).round : nil }
  end
end
