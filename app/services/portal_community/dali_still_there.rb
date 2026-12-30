# «Sigue igual» sin desdecirse (docs/dali_terceros_y_correo_plan.md §9, primera medición): Dali había dado bien la causa y, al insistirle,
# aseguraba que no era esa. Lo que ya se dijo solo se descarta con prueba: la misma revisión se repitió y ya no lo trae. Mientras no la haya
# y explique lo que cuenta, contesta el código: qué sigue ahí, y pregunta qué hizo y qué ve. Se incluye en PortalCommunity::DaliDeepReview.
module PortalCommunity::DaliStillThere
  ALREADY = 'La revisión ya trajo la causa y no hay prueba de que ya no esté: explícasela, no la descartes.'.freeze
  # Estos cuentan lo que ya pasó: siguen saliendo aunque ya lo haya corregido.
  PAST = /\A(?:message|import|agent_turn|campaign|conversation|scheduled)\.|\.failed/
  Checked = Struct.new(:verdict, :cause)

  private

  # La revisión ya trajo la causa, o la que se le dijo sigue ahí: investigar otra vez era lo que lo hacía desdecirse.
  def known_already?(session, tools)
    return false unless session&.causes.present? && PortalCommunity::DeepReview.new(session.reload).possible?

    return judge(session) == :explained || (@still_there = still_there(session, tools)).present? if outcome.still?

    !Support::AutoInvestigation.known_cause?(session) && judge(session) == :explained # si ya es «falla», DeepReview se niega sola
  end

  # La causa que ya se le dijo, sigue ahí y explica su problema; o nil.
  def still_there(session, tools)
    left = outcome.still? ? told_causes.reject { |cause| gone?(cause, tools) } : []
    return if left.empty?

    codes = left.pluck('code')
    check = cause_check(session, session.causes.pluck('code') - codes)
    return if check.verdict == :unexplained

    left.find { |cause| cause['code'] == check.cause } || left.first
  end

  def told_causes = outcome.still.causes.reject { |cause| cause['code'].match?(Support::AutoInvestigation::OURS) }

  def gone?(cause, tools)
    again = same_check(cause, tools)
    again.any? && again.none? { |report| finds?(report, cause) }
  end

  def same_check(cause, tools) = tools.support_reports.select { |report| cause.values_at('check', 'target') == [report.check, report.target] }
  def finds?(report, cause) = report.findings.any? { |finding| finding.problem? && finding.code == cause['code'] }

  def still_there_text(cause, tools)
    seen = tools.support_reports.any? { |report| finds?(report, cause) }
    key = seen ? :still_there : :still_told
    key = :still_past if cause['code'].match?(PAST)
    [deep_text(key, cause: cause['title']), deep_text(:what_did_you_do)].join("\n\n")
  end

  # Una sola vez por lo mismo en cada respuesta: cuesta una llamada.
  def cause_check(session, told)
    @cause_checks ||= {}
    @cause_checks[[session.id, session.causes.pluck('code').uniq, told.sort]] ||= begin
      check = PortalCommunity::CauseCheck.new(session: session, messages: asked_so_far, told: told)
      verdict = check.verdict { |body| post_raw(api_key, body.merge(model: model)) if api_key.present? && !ai_blocked? }
      Checked.new(verdict, check.cause)
    end
  end
end
