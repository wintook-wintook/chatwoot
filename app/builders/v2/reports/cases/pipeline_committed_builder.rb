# frozen_string_literal: true

# Dashboard de ventas › Comprometidas (2026-12-17): lo que el cliente prometió, en cuatro cortes por la fecha que dio,
# de lo más urgente a lo más lejano. Ninguna cae en dos: vencidas · esta semana (de hoy al domingo) · resto del mes ·
# después. Los mismos cortes que «Comprometido por tipo» (PipelineCommittedByType), con los filtros de la página.
#
#   → { total:, open_value:, currencies:, by_type:,
#       buckets: [{ key:, from:, to:, count:, values:, items: [...] }] }   items: hasta LIMIT por corte, por fecha y monto
class V2::Reports::Cases::PipelineCommittedBuilder < V2::Reports::Cases::PipelineBuilder
  LIMIT = 50

  def build
    { total: money_rows(committed_open), open_value: money_rows(open_scope), currencies: currencies,
      by_type: committed_by_type, buckets: ranges.map { |key, range| bucket(key, range) } }
  end

  private

  def ranges
    today = Time.zone.today
    week_end = today.end_of_week
    month_end = [today.end_of_month, week_end].max
    { 'overdue' => [nil, today - 1], 'this_week' => [today, week_end],
      'rest_of_month' => [week_end + 1, month_end], 'later' => [month_end + 1, nil] }
  end

  def bucket(key, range)
    from, to = range
    scope = from && to && from > to ? committed_open.none : committed_open.where(expected_close_at: from..to)
    { key: key, from: from, to: to, count: scope.count, values: money_rows(scope), items: items(scope) }
  end

  def items(scope)
    list = scope.includes(:assignee, :contact, :organization, :case_type, :case_type_column)
                .order(:expected_close_at, Arel.sql('case_tickets.amount DESC NULLS LAST')).limit(LIMIT).to_a
    moves = CaseEvent.where(case_ticket_id: list.map(&:id), event_type: :commitment_changed)
                     .where("case_events.payload->>'action' = 'moved'").group(:case_ticket_id).count
    list.map { |ticket| item(ticket, moves[ticket.id].to_i) }
  end

  # moved: cuántas veces ha movido la fecha (una promesa que se mueve seguido es la que hay que cuidar).
  def item(ticket, moved)
    opportunity_row(ticket).merge(client: (ticket.organization || ticket.contact)&.name, case_type_name: ticket.case_type&.name,
                                  note: ticket.commit_note, moved: moved,
                                  days_late: [(Time.zone.today - ticket.expected_close_at).to_i, 0].max)
  end
end
