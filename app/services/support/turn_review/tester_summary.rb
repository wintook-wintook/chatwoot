# A2 (docs/dali_terceros_y_correo_plan.md §7): «¿qué le falta a mi agente?» con lo que ya guardó el Probador: los 👎 sin corregir,
# juntos por causa, y las pruebas que hoy fallan (y cuáles antes salían bien). Solo lee; sin IA.
class Support::TurnReview::TesterSummary
  RECENT = 90.days
  RUNS = 30
  SHOWN = 3
  EXAMPLE = 90

  def initialize(agent)
    @agent = agent
  end

  def call = [marks, tests].compact

  private

  def build(...) = Support::TurnReview.finding(...)

  # ---- 👎 ----
  def logs
    @logs ||= AgentTestLog.open_review.where(account_id: @agent.account_id, tracking_template_id: @agent.id, created_at: RECENT.ago..)
                          .order(created_at: :desc).limit(200).to_a
  end

  def marks
    return if logs.empty?

    count = logs.map { |log| log.message_id || "log#{log.id}" }.uniq.size
    marked = count == 1 ? 'respuesta marcada' : 'respuestas marcadas'
    build('none.tester_open', 'warn', "#{count} #{marked} con 👎 sin corregir",
          detail: causes, action: 'Corrige lo que dice cada una y pulsa «Corregido · probar de nuevo».',
          where: Support::TurnReview::TesterMark::WHERE)
  end

  def causes
    groups = logs.group_by { |log| Support::TurnReview::TesterMark.likely(log)&.last || 'todavía sin causa' }
    lines = groups.sort_by { |_cause, found| -found.size }.first(SHOWN).map do |cause, found|
      "#{cause.upcase_first}: #{found.size} (debió responder «#{found.first.feedback.to_s.squish.truncate(EXAMPLE)}»)"
    end
    "#{lines.join(' · ')}."
  end

  # ---- pruebas ----
  def tests
    failing = results.select { |_id, found| found.first == false }.keys
    return if failing.empty?

    worse = failing.select { |id| results[id][1] }
    build('none.tester_tests', 'warn', "#{failing.size} de sus #{results.size} pruebas #{failing.size == 1 ? 'falla' : 'fallan'}",
          detail: [names('Antes salían bien', worse), names('Las que fallan', failing - worse)].compact.join(' '),
          action: 'Revisa qué cambió en el agente y corre el lote otra vez.', where: 'Agentes IA › Probador › Lotes de pruebas')
  end

  def names(label, ids)
    "#{label}: #{ids.first(SHOWN).map { |id| "«#{@cases[id]}»" }.join(', ')}#{" y #{ids.size - SHOWN} más" if ids.size > SHOWN}." if ids.any?
  end

  # { prueba => [cómo salió la última vez, la anterior…] }, solo con la misma búsqueda (como AgentTester::Regressions).
  def results
    @results ||= begin
      found = Hash.new { |hash, id| hash[id] = [] }
      runs.each { |run| Array(run.results).each { |row| found[row['case_id'].to_i] << (row['ok'] == true) } }
      @cases = AgentTestCase.where(id: found.keys - counted).pluck(:id, :name).to_h
      found.slice(*@cases.keys)
    end
  end

  def runs
    all = AgentTestRun.where(account_id: @agent.account_id, tracking_template_id: @agent.id, status: 'done', created_at: RECENT.ago..)
                      .order(created_at: :desc).limit(RUNS).to_a
    all.select { |run| run.seleccion == all.first.seleccion }
  end

  # Las pruebas de un 👎 que ya se contó arriba.
  def counted = logs.filter_map(&:agent_test_case_id)
end
