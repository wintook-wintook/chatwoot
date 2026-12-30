# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F19 (docs/agente_soporte_plan.md §10.2, D16): los hallazgos que traen arreglo
# se vuelven tarjetas «Arreglar» (las mismas propuestas que esperan «Confirmar»). El modelo no las arma ni las ve por
# dentro: salen de la revisión. En el panel y, desde F23 (D17a), también en el chat del Centro de ayuda, con las mismas
# reglas; solo si la persona puede (D16d) y si el problema sigue. La ficha recuerda desde dónde se pidió.
# La tarjeta lleva una ficha de un solo uso (Support::FixTicket); Assistant::SupportFixRunner la cobra al confirmar.
module Assistant::SupportFixOffers
  SUPPORT_MAX_FIXES = 3

  STILL_NOTE = 'Lo marcado ya_explicado se lo dijiste antes de «Sigue igual»: no lo expliques ni des sus pasos otra vez. Si hay otro ' \
               'hallazgo que explique SU problema, dilo con su paso. Si no, di en una línea que la revisión sale igual y pregúntale ' \
               'qué probó de lo que le dijiste y qué ve ahora.'

  # Lo que se ha revisado en este mensaje ([Support::Report]).
  def support_reports = @support_reports ||= []

  private

  # Lo que ve el modelo; las tarjetas «Arreglar» solo por su título (fixes_offered), no por dentro.
  def support_check_result(session, reports, args, fixes)
    auto_case = support_auto_case(session)
    briefs = reports.map { |report| support_without_told(support_brief(support_only_named_channel(report, args))) }
    { session_id: session.id, reports: briefs.map { |brief| support_without_case(brief, auto_case) },
      still_note: (STILL_NOTE if @support_told.present?),
      past_solutions: session.suggestions.map { |solution| support_solution_brief(solution) },
      conversation_log: support_conversation_log(args), auto_case: auto_case,
      known_fault: auto_case.to_h[:known] || false, # dicho en claro: si le preguntan si ya la conocían, el modelo lo inventaba (K6)
      fixes_offered: fixes.map { |fix| fix.dig('labels', 'rows', 0, 1) }.presence }.compact
  end

  # «Sigue igual»: con el consejo a la mano, el modelo lo repetía aunque la regla lo prohíbe (banco F5, 23/12/2026). De lo que ya
  # le explicó solo le llega el título.
  def support_without_told(report)
    return report if @support_told.blank? || report['findings'].blank?

    findings = report['findings'].map do |item|
      @support_told.include?(item['code']) ? item.slice('code', 'status', 'title').merge('ya_explicado' => true) : item
    end
    report.merge('findings' => findings)
  end

  def support_fix_proposals(reports, session)
    return [] if @support_offer_fixes == false # por un canal no se arregla nada (Dali Soporte por canales, D19)

    reports.grep(Support::Report).flat_map(&:findings).select { |finding| finding.fix && finding.problem? }
           .uniq(&:fix).first(SUPPORT_MAX_FIXES)
           .filter_map { |finding| support_fix_proposal(finding, session) }
  end

  def support_fix_proposal(finding, session)
    fix = Support::Fixes.build(finding.fix['key'], account: @account, user: @user, grant: @grant, params: finding.fix['params'])
    return unless support_fix_offerable?(fix)

    token = Support::FixTicket.issue!(account: @account, user: @user, fix: finding.fix.merge('source' => @support_source || 'panel'),
                                      finding_code: finding.code, session_id: session.id)
    preview = fix.preview
    { 'id' => SecureRandom.hex(6), 'type' => 'support_fix', 'payload' => { 'ticket' => token }, 'status' => 'pending',
      'labels' => support_fix_labels(fix, preview) }
  rescue StandardError => e
    Rails.logger.warn("[Support::Fix] #{finding.fix['key']}: #{e.message}")
    nil
  end

  # Puede, nada lo impide, el problema sigue y, si hay que elegir, hay de dónde.
  def support_fix_offerable?(fix)
    return false unless fix&.allowed? && fix.blocker.nil? && fix&.needed?

    fix.options.nil? || fix.options.any?
  end

  # Lote 2 (F22): si hay que elegir, la tarjeta trae la pregunta y las opciones (las arma el servidor).
  def support_fix_labels(fix, preview)
    rows = [['WHAT', preview[:what]], ['CHANGE', preview[:change]], ['UNDO', preview[:reversible] ? 'Sí: se guarda cómo estaba' : 'No hace falta']]
    options = fix.options&.map { |value, text| { 'value' => value.to_s, 'label' => text } }
    { 'rows' => rows, 'question' => (fix.question if options), 'options' => options }.compact
  end
end
