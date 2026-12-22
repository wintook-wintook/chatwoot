# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F19 (docs/agente_soporte_plan.md §10.2, D16): los hallazgos que traen arreglo
# se vuelven tarjetas «Arreglar» (las mismas propuestas que esperan «Confirmar»). El modelo no las arma ni las ve por
# dentro: salen de la revisión. Solo en el panel (D16b), solo si la persona puede (D16d) y si el problema sigue.
# La tarjeta lleva una ficha de un solo uso (Support::FixTicket); Assistant::SupportFixRunner la cobra al confirmar.
module Assistant::SupportFixOffers
  SUPPORT_MAX_FIXES = 3

  private

  # Lo que ve el modelo; las tarjetas «Arreglar» solo por su título (fixes_offered), no por dentro.
  def support_check_result(session, reports, args, fixes)
    { session_id: session.id, reports: reports.map { |report| support_brief(support_only_named_channel(report, args)) },
      past_solutions: session.suggestions.map { |solution| support_solution_brief(solution) },
      auto_case: support_auto_case(session), fixes_offered: fixes.map { |fix| fix.dig('labels', 'rows', 0, 1) }.presence }.compact
  end

  def support_fix_proposals(reports, session)
    return [] if @support_source == 'portal'

    reports.grep(Support::Report).flat_map(&:findings).select { |finding| finding.fix && finding.problem? }
           .uniq(&:fix).first(SUPPORT_MAX_FIXES)
           .filter_map { |finding| support_fix_proposal(finding, session) }
  end

  def support_fix_proposal(finding, session)
    fix = Support::Fixes.build(finding.fix['key'], account: @account, user: @user, grant: @grant, params: finding.fix['params'])
    return unless fix&.allowed? && fix.blocker.nil? && fix&.needed?

    token = Support::FixTicket.issue!(account: @account, user: @user, fix: finding.fix, finding_code: finding.code, session_id: session.id)
    preview = fix.preview
    { 'id' => SecureRandom.hex(6), 'type' => 'support_fix', 'payload' => { 'ticket' => token }, 'status' => 'pending',
      'labels' => { 'rows' => [['WHAT', preview[:what]], ['CHANGE', preview[:change]],
                               ['UNDO', preview[:reversible] ? 'Sí: se guarda cómo estaba' : 'No hace falta']] } }
  rescue StandardError => e
    Rails.logger.warn("[Support::Fix] #{finding.fix['key']}: #{e.message}")
    nil
  end
end
