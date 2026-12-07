# frozen_string_literal: true

# Informes › Análisis de conversaciones — los números de cada persona en el período, directo de la base (sin IA):
# conversaciones que atendió, las que esperan su respuesta, minutos promedio a la primera respuesta y oportunidades
# que creó y ganó.
#
#   Cases::Ai::ConversationStats.for(account, [user_id, …], range) → { user_id => { 'handled' => 40, … } }
module Cases::Ai::ConversationStats
  module_function

  def for(account, user_ids, range)
    scope = Cases::Ai::ConversationSample.scope(account, range: range).where(assignee_id: user_ids)
    handled = scope.group(:assignee_id).count
    waiting = scope.open.where.not(waiting_since: nil).group(:assignee_id).count
    first_reply = first_reply_minutes(scope)
    created, won = opportunities(account, user_ids, range)
    user_ids.index_with do |id|
      { 'handled' => handled[id].to_i, 'unanswered' => waiting[id].to_i, 'first_reply_minutes' => first_reply[id]&.to_f&.round,
        'opportunities' => created[id].to_i, 'won' => won[id].to_i }
    end
  end

  def first_reply_minutes(scope)
    scope.where.not(first_reply_created_at: nil).group(:assignee_id)
         .average(Arel.sql('EXTRACT(EPOCH FROM (conversations.first_reply_created_at - conversations.created_at)) / 60'))
  end

  def opportunities(account, user_ids, range)
    scope = account.case_tickets.commercial.where(assignee_id: user_ids)
    created = (range ? scope.where(created_at: range) : scope).group(:assignee_id).count
    won = scope.outcome_won
    won = won.where(outcome_at: range) if range
    [created, won.group(:assignee_id).count]
  end
end
