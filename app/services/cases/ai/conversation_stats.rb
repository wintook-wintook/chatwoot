# frozen_string_literal: true

# Informes › Análisis de conversaciones — los números de cada persona en el período, directo de la base (sin IA):
# conversaciones que atendió, las que esperan su respuesta, minutos típicos a la primera respuesta (desde que escribió el
# cliente; sin lo que contestó la IA), qué tanto contesta en menos de 5 minutos y oportunidades que creó y ganó.
# Desde 2026-12-07 salen de Reports::AttentionByUser: los mismos que Informes › Por usuario.
#
#   Cases::Ai::ConversationStats.for(account, [user_id, …], range) → { user_id => { 'handled' => 40, … } }
module Cases::Ai::ConversationStats
  module_function

  def for(account, user_ids, range)
    rows = Reports::AttentionByUser.new(account, range: range, user_ids: user_ids).by_user
    user_ids.index_with do |id|
      row = rows[id] || {}
      { 'handled' => row[:handled].to_i, 'unanswered' => row[:unanswered].to_i,
        'first_reply_minutes' => minutes(row[:first_response] || row[:reply_time]), 'on_time_pct' => row[:on_time_pct],
        'opportunities' => row[:opportunities].to_i, 'won' => row[:won].to_i }
    end
  end

  def minutes(seconds)
    seconds && (seconds / 60.0).round
  end

  def opportunities(account, user_ids, range)
    scope = account.case_tickets.commercial.where(assignee_id: user_ids)
    created = (range ? scope.where(created_at: range) : scope).group(:assignee_id).count
    won = scope.outcome_won
    won = won.where(outcome_at: range) if range
    [created, won.group(:assignee_id).count]
  end
end
