# frozen_string_literal: true

# Informes › Conversaciones › Por usuario (2026-12-07): cómo atiende cada persona, con las mismas reglas que el resto de
# los informes (Reports::AttentionRules, tiempo típico de Reports::Typical) y los mismos números que el análisis por
# usuario y Dali (Cases::Ai::ConversationStats los toma de aquí):
#
#   handled            conversaciones con clientes que atendió (con movimiento en el período; sin chat interno)
#   unanswered         las suyas abiertas en que el cliente espera respuesta ahora
#   first_response     tiempo típico de su primera respuesta (segundos, desde que escribió el cliente)
#   reply_time         tiempo típico de sus respuestas después de la primera
#   on_time_pct        de sus respuestas, cuántas en menos de 5 minutos (por ciento)
#   responses          cuántas respuestas suyas se midieron
#   opportunities/won  oportunidades que creó y ganó en el período
#
#   Reports::AttentionByUser.new(account, range: 30.days.ago..Time.current).call
#   → { people: [{ user_id:, name:, … }], ai: { responses:, reply_time:, on_time_pct: }, team: { … } }
class Reports::AttentionByUser
  ON_TIME = 5.minutes

  def initialize(account, range:, business_hours: false, user_ids: nil)
    @account = account
    @range = range
    @column = business_hours ? :value_in_business_hours : :value
    @user_ids = user_ids
  end

  def call
    { people: people, ai: ai, team: team }
  end

  def people
    users = @account.users.where(id: user_ids)
    users.map { |user| row(user) }.select { |r| r[:handled].positive? || r[:responses].positive? || r[:unanswered].positive? }
         .sort_by { |r| [-r[:handled], -r[:responses]] }
  end

  def ai
    events = in_range(@account.reporting_events.where(name: Reports::AttentionRules::AI_NAMES.values))
    { responses: events.count, reply_time: Reports::Typical.value(events, @column),
      on_time_pct: Reports::Typical.within(events, @column, ON_TIME) }
  end

  def team
    events = responses
    { handled: conversations.count, unanswered: conversations_now.where.not(waiting_since: nil).count,
      first_response: Reports::Typical.value(events.where(name: 'first_response'), @column),
      reply_time: Reports::Typical.value(events.where(name: 'reply_time'), @column),
      on_time_pct: Reports::Typical.within(events, @column, ON_TIME), responses: events.count }
  end

  # { user_id => fila } para quien ya tiene la lista de personas (Cases::Ai::ConversationStats).
  def by_user
    @account.users.where(id: user_ids).index_with { |user| row(user) }.transform_keys(&:id)
  end

  private

  def user_ids
    @user_ids || @account.account_users.pluck(:user_id)
  end

  def row(user)
    id = user.id
    { user_id: id, name: user.available_name, handled: handled[id].to_i, unanswered: waiting[id].to_i,
      responses: response_counts[id].to_i, opportunities: opportunities.first[id].to_i, won: opportunities.last[id].to_i }
      .merge(timing(id))
  end

  def timing(id)
    { first_response: first_response[id], reply_time: reply_time[id], on_time_pct: on_time[id] }
  end

  def conversations
    @conversations ||= Cases::Ai::ConversationSample.scope(@account, range: @range)
  end

  def conversations_now
    Cases::Ai::ConversationSample.scope(@account).open
  end

  def handled = (@handled ||= conversations.where(assignee_id: user_ids).group(:assignee_id).count)

  def waiting
    @waiting ||= conversations_now.where(assignee_id: user_ids).where.not(waiting_since: nil).group(:assignee_id).count
  end

  def responses
    in_range(@account.reporting_events.where(name: Reports::AttentionRules::RESPONSE_NAMES))
  end

  def in_range(events) = @range ? events.where(created_at: @range) : events

  def mine = responses.where(user_id: user_ids)

  def first_response = (@first_response ||= Reports::Typical.grouped(mine.where(name: 'first_response'), :user_id, @column))

  def reply_time = (@reply_time ||= Reports::Typical.grouped(mine.where(name: 'reply_time'), :user_id, @column))

  def response_counts = (@response_counts ||= mine.group(:user_id).count)

  def on_time
    @on_time ||= begin
      quick = mine.where(@column => ..ON_TIME.to_i).group(:user_id).count
      response_counts.to_h { |id, total| [id, total.zero? ? nil : ((quick[id].to_i * 100.0) / total).round] }
    end
  end

  def opportunities
    @opportunities ||= Cases::Ai::ConversationStats.opportunities(@account, user_ids, @range)
  end
end
