# Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): cómo van las revisiones de Dali en todas las empresas (chat del
# Centro de ayuda y panel), para decidir qué revisiones hacer después. Solo para quien revisa las soluciones.
#   Support::OutcomesReport.new(days: 30).call → { totals:, topics:, causes:, pending: }
class Support::OutcomesReport
  PERIODS = [7, 30, 90].freeze
  CAUSES = 8
  PENDING = 20
  SHOWN = %w[resolved escalated unconfirmed].freeze # los estados que se ven por tema
  PROBLEMS = Support::Finding::PROBLEMS.map { |status| "'#{status}'" }.join(', ').freeze
  FOUND = "EXISTS (SELECT 1 FROM jsonb_array_elements(support_sessions.findings) f WHERE f->>'status' IN (#{PROBLEMS}))".freeze

  def initialize(days: 30)
    @days = PERIODS.include?(days.to_i) ? days.to_i : 30
    @scope = SupportSession.where(support_sessions: { created_at: @days.days.ago.. })
  end

  def call = { days: @days, totals: totals, topics: topics, causes: causes, pending: pending }

  private

  def totals
    statuses = @scope.group(:status).count
    { total: statuses.values.sum, no_cause: no_cause.count, still_failing: @scope.where('still_failing_count > 0').count }
      .merge(SupportSession::STATUSES.index_with { |status| statuses[status].to_i })
  end

  def no_cause = @scope.where("NOT (#{FOUND})")

  # Primero los temas donde más se queda sin causa.
  def topics
    all = @scope.group(:topic, :status).count
    missing = no_cause.group(:topic).count
    rows = all.keys.map(&:first).uniq.map do |topic|
      counts = SHOWN.to_h { |status| [status.to_sym, all[[topic, status]].to_i] }
      { topic: topic, total: all.sum { |(name, _status), count| name == topic ? count : 0 }, no_cause: missing[topic].to_i, **counts }
    end
    rows.sort_by { |row| [-row[:no_cause], -row[:total], row[:topic].to_s] }
  end

  # Lo que más se encuentra: una vez por revisión.
  def causes
    @scope.joins('CROSS JOIN LATERAL jsonb_array_elements(support_sessions.findings) f').where("f->>'status' IN (#{PROBLEMS})")
          .where("f->>'code' NOT LIKE '%.overview'").group("f->>'code'")
          .order(Arel.sql('COUNT(DISTINCT support_sessions.id) DESC'), Arel.sql("f->>'code'")).limit(CAUSES)
          .pluck(Arel.sql("f->>'code'"), Arel.sql("MAX(f->>'title')"), Arel.sql('COUNT(DISTINCT support_sessions.id)'))
          .map { |code, title, count| { code: code, title: title, count: count } }
  end

  # Las que Dali no resolvió: sin causa o «Sigue igual». Con la plática, para leerla.
  def pending
    sessions = @scope.where.not(status: 'resolved').where("NOT (#{FOUND}) OR still_failing_count > 0")
                     .includes(:account).order(id: :desc).limit(PENDING).to_a
    chats = PortalChatMessage.where(support_session_id: sessions.map(&:id)).distinct.pluck(:support_session_id, :portal_chat_id).to_h
    sessions.map do |session|
      { id: session.id, problem: session.problem, topic: session.topic, status: session.status, account: session.account.name,
        still_failing: session.still_failing_count, chat_id: chats[session.id], created_at: session.created_at.to_i }
    end
  end
end
