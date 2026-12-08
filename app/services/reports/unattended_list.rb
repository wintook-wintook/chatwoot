# frozen_string_literal: true

# Informes › Análisis de conversaciones › «Sin atender ahora» (2026-12-08): las conversaciones abiertas donde el
# cliente escribió y nadie le contestó (Reports::AttentionRules), agrupadas por cuánto lleva esperando, cada una con su
# liga. Al momento, sin IA. Sin el chat interno.
#
#   Reports::UnattendedList.new(account, assignee_id: nil).call
#   → { total:, never:, groups: [{ key: 'day'|'hour'|'five'|'new', count:, items: [{ id, contact, inbox, assignee,
#        waiting_from, never, level }] }] }   level: escalamiento de este ciclo (0, 1 aviso, 2 escalada)
class Reports::UnattendedList
  # Más de 1 día, más de 1 hora, más de 5 minutos, menos de 5 minutos (recién llegó).
  GROUPS = [['day', 1.day], ['hour', 1.hour], ['five', 5.minutes], ['new', 0]].freeze
  LIMIT = 50 # por grupo

  def initialize(account, assignee_id: nil)
    @account = account
    @assignee_id = assignee_id
  end

  def call
    rows = scope.to_a
    groups = GROUPS.map do |key, _|
      items = rows.select { |row| group_of(row) == key }
      { key: key, count: items.size, items: items.first(LIMIT).map { |row| item(row) } }
    end
    { total: rows.size, never: rows.count { |row| !row.ever_replied }, groups: groups }
  end

  private

  def scope
    conversations = @account.conversations.open.unattended
                            .where.not(inbox_id: Reports::AttentionRules.internal_inbox_ids(@account))
    conversations = conversations.where(assignee_id: @assignee_id) if @assignee_id
    conversations.includes(:contact, :inbox, :assignee)
                 .select('conversations.*', "#{Reports::AttentionRules::WAITING_FROM_SQL} AS waiting_from",
                         "#{Reports::AttentionRules::EVER_REPLIED_SQL} AS ever_replied")
                 .order(Arel.sql('waiting_from ASC NULLS LAST'))
  end

  def group_of(row)
    waited = Time.current - (row.waiting_from || row.created_at)
    GROUPS.find { |_, limit| waited >= limit }.first
  end

  def item(row)
    from = row.waiting_from || row.created_at
    { id: row.display_id, contact: row.contact&.name, inbox: row.inbox&.name, assignee: row.assignee&.available_name,
      waiting_from: from, never: !row.ever_replied, level: escalation_level(row, from) }
  end

  # Nivel de escalamiento de este ciclo de espera (Conversations::Escalation::Runner): 0, 1 aviso, 2 escalada.
  def escalation_level(row, from)
    state = row.additional_attributes.to_h['escalation'].to_h
    state['from'] == from.utc.iso8601 ? state['level'].to_i : 0
  end
end
