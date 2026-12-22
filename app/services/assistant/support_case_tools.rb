# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F10 (docs/agente_soporte_plan.md, D6): levantar un caso a soporte.
#   support_offer_case  ofrece el caso: trae los botones «Sí, levanta el caso» / «No, así está bien» (panel y portal)
#   support_escalate    lo levanta con el diagnóstico, SOLO después de que el usuario dijo que sí (Support::Escalation)
# El automático (capa ④, falla nuestra) lo levanta support_check sin preguntar. Se incluye en Assistant::SupportTools.
module Assistant::SupportCaseTools
  CASE_YES = 'Sí, levanta el caso a soporte'
  CASE_NO = 'No, así está bien'
  RECENT_SESSION = 2.hours

  def support_offer_case(args)
    session = support_open_session!(args)
    unless Support::Escalation.available?
      return { result: { error: 'Ahora no se pueden levantar casos a soporte; dile que escriba a su administrador.' } }
    end

    { result: { session_id: session.id, ask: '¿Levanto un caso a soporte con lo que revisamos?', buttons: [CASE_YES, CASE_NO] },
      suggestions: [CASE_YES, CASE_NO] }
  end

  def support_escalate(args)
    session = support_open_session!(args)
    ticket = Support::Escalation.new(session).raise!(note: args['note'])
    { result: { ok: true, raised: ticket.present?, tell_user: 'Ya lo pasamos al equipo de soporte de Kontrolya con lo que revisamos; ' \
                                                              "te escriben a tu correo (#{@user.email})." } }
  end

  private

  # El historial entre turnos es solo texto: si no trae session_id, la revisión abierta más reciente (RECENT_SESSION).
  def support_open_session!(args)
    open = support_sessions.open_sessions
    found = if args['session_id'].present?
              open.find_by(id: args['session_id'])
            else
              open.where(updated_at: RECENT_SESSION.ago..).order(updated_at: :desc).first
            end
    found || raise(ArgumentError, 'No encontré esa revisión abierta.')
  end

  # Falla nuestra en esta revisión → caso sin preguntar (o nota en el de otra empresa con lo mismo). nil si no aplica.
  def support_auto_case(session)
    ticket = Support::Escalation.new(session).automatic!
    ticket && { raised: true, tell_user: 'Es una falla nuestra: ya la pasamos al equipo de soporte de Kontrolya, no tienes que hacer nada.' }
  rescue StandardError => e
    Rails.logger.error("[Support] caso automático de la revisión #{session.id}: #{e.message}")
    nil
  end
end
