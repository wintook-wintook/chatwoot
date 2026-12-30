# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F10 (docs/agente_soporte_plan.md, D6): levantar un caso a soporte.
#   support_offer_case  ofrece el caso: trae los botones «Sí, levanta el caso» / «No, así está bien» (panel y portal)
#   support_escalate    lo levanta con el diagnóstico, SOLO después de que el usuario dijo que sí (Support::Escalation)
# El automático (capa ④, falla nuestra) lo levanta support_check sin preguntar. Se incluye en Assistant::SupportTools.
module Assistant::SupportCaseTools
  CASE_YES = 'Sí, levanta el caso a soporte'
  CASE_NO = 'No, así está bien'
  RECENT_SESSION = 2.hours
  OUR_FAULT = /\A(?:system\.|agent_turn\.ours\.internal_error\z)|\.server_error\z/
  FAULT_NEW = 'Además, encontramos una falla nuestra y ya la pasamos al equipo de soporte de Kontrolya; de esa parte no tienes que hacer nada.'
  FAULT_KNOWN = 'Encontramos una falla nuestra que ya tenemos registrada y la está viendo el equipo de soporte de Kontrolya; de esa parte ' \
                'no tienes que levantar un caso.'
  FAULT_MEANWHILE = 'Mientras queda: %<steps>s'
  FAULT_FIXED = 'Encontramos una falla nuestra que se corrigió el %<date>s. ¿Te sigue pasando?'

  def support_offer_case(args)
    return support_already_raised if support_escalated_recently?(args)

    session = support_open_session!(args)
    back = support_fault_back(session)
    return back if back

    unless Support::Escalation.available?
      return { result: { error: 'Ahora no se pueden levantar casos a soporte; dile que escriba a su administrador.' } }
    end

    { result: { session_id: session.id, ask: '¿Levanto un caso a soporte con lo que revisamos?', buttons: [CASE_YES, CASE_NO] },
      suggestions: [CASE_YES, CASE_NO] }
  end

  def support_escalate(args)
    return support_already_raised if support_escalated_recently?(args)

    session = support_open_session!(args)
    back = support_fault_back(session)
    return back if back

    ticket = Support::Escalation.new(session).raise!(note: args['note'])
    @support_case_raised = true
    { result: { ok: true, raised: ticket.present?, tell_user: 'Ya lo pasamos al equipo de soporte de Kontrolya con lo que revisamos; ' \
                                                              "te escriben a tu correo (#{@user.email})." } }
  end

  # Ya levantado en este turno: fuera los botones «Sí / No» que quedaron de ofrecerlo (F11).
  def support_final_suggestions(list) = @support_case_raised ? list - [CASE_YES, CASE_NO] : list

  private

  # El historial entre turnos es solo texto: la IA puede no saber el session_id (o inventarlo). Vale el que trae si es una
  # revisión abierta de esta persona; si no, la abierta más reciente (RECENT_SESSION).
  def support_open_session!(args)
    support_find_open(args) || raise(ArgumentError, 'No encontré esa revisión abierta.')
  end

  def support_find_open(args)
    open = support_sessions.open_sessions
    (open.find_by(id: args['session_id']) if args['session_id'].present?) ||
      open.where(updated_at: RECENT_SESSION.ago..).order(updated_at: :desc).first
  end

  # Ninguna abierta, pero una que ya pasó a soporte hace poco (p. ej. por el caso automático): no se levanta otro.
  def support_escalated_recently?(args)
    return false if support_find_open(args)

    support_sessions.where(status: 'escalated', closed_at: RECENT_SESSION.ago..).where.not(case_ticket_id: nil).exists?
  end

  def support_already_raised
    @support_case_raised = true
    { result: { ok: true, already_raised: true,
                tell_user: 'Esto ya está con el equipo de soporte de Kontrolya, con todo lo que revisamos; te escriben a tu correo ' \
                           "(#{@user.email}). No hace falta levantar otro caso." } }
  end

  # Se le dijo que ya estaba corregida y contestó que le sigue pasando: si de verdad volvió a salir, se reabre ese caso; no va en otro.
  def support_fault_back(session)
    return unless Support::Escalation.available? && Support::SystemFault.new(session).returned?

    reopened = support_auto_case(session)
    return unless reopened.to_h[:raised]

    @support_case_raised = true
    { result: { ok: true, already_raised: true, tell_user: reopened[:tell_user] } }
  end

  # Falla nuestra en esta revisión → caso sin preguntar (o nota en el que ya hay de lo mismo). nil si no aplica.
  # known: ya se conocía. De ella nunca se dice a cuántos les pasa, a quién, en qué archivo ni cuándo queda.
  def support_auto_case(session)
    escalation = Support::Escalation.new(session)
    escalation.automatic!
    outcomes = escalation.fault_outcomes
    return if outcomes.empty?

    { raised: outcomes.any?(&:ticket), known: outcomes.any?(&:known).presence,
      tell_user: outcomes.map { |outcome| support_fault_text(outcome.known) }.uniq.join(' ') }.compact
  rescue StandardError => e
    Rails.logger.error("[Support] caso automático de la revisión #{session.id}: #{e.message}")
    nil
  end

  def support_fault_text(known)
    return FAULT_NEW if known.nil?
    return format(FAULT_FIXED, date: known.fixed_at.in_time_zone(@zone).strftime('%d/%m')) if known.fixed?

    [FAULT_KNOWN, (format(FAULT_MEANWHILE, steps: known.workaround) if known.workaround)].compact.join(' ')
  end

  # Ya registrada o recién pasada al equipo: sin el «Levanta un caso» de la revisión, que el modelo repetía.
  def support_without_case(report, auto_case)
    return report if report['findings'].blank? || auto_case.to_h.values_at(:known, :raised).none?

    report.merge('findings' => report['findings'].map { |item| item['code'].match?(OUR_FAULT) ? item.except('action') : item })
  end
end
