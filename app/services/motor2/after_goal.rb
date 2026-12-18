# frozen_string_literal: true

# Campañas con IA — el contacto ya lo logró (confirmó, se registró, compró, pagó) y vuelve a escribir: «¿hay
# estacionamiento?», «al final no voy a poder». El seguimiento ya estaba cerrado y nadie le contestaba (2026-12-14).
# Se abre solo para ese turno (Motor2::Reply) y, si nada cambió, se vuelve a cerrar: no hay toques ni seguimiento corto.
#
# Generar citas (2026-12-18): también después de agendar y después del botón «Tengo dudas» del correo. Antes la IA se
# retiraba y el «¿me das más información?» se quedaba sin respuesta hasta que la persona entraba. Ahora la IA contesta
# las dudas con lo que sabe, sin volver a ofrecer cita, y con lo que le diga al cliente (note) sabe qué ya pasó. Si la
# persona ya escribió en la conversación, la IA no contesta (TrackingCampaigns::HandoffAttention / human_stepped_in?).
#
#   memoria: motor2_state['after_goal'] = true, motor2_state['after_goal_note'] = 'lo que ya pasó' (opcional)
module Motor2::AfterGoal
  FLAG = 'after_goal'
  NOTE = 'after_goal_note'
  CLOSED = %w[objective_met paused].freeze
  # Para Motor2.tracking_for: los cerrados que todavía contestan.
  SQL = "contact_trackings.status IN ('objective_met', 'paused') AND contact_trackings.motor2_state ->> 'after_goal' = 'true'"
  # Solo en estas campañas sigue contestando después de agendar o de pedir que lo contacten (comportamiento nuevo, primero
  # en un tipo).
  BOOKING_KINDS = %w[appointments].freeze

  module_function

  def mark!(tracking, note: nil)
    return unless tracking.tracking_campaign&.motor2?

    state = tracking.motor2_state.to_h.merge(FLAG => true, NOTE => note.presence).compact
    tracking.update_columns(motor2_state: state) # rubocop:disable Rails/SkipsModelValidations
  end

  def booking_kind?(tracking) = BOOKING_KINDS.include?(tracking.tracking_campaign&.brief.to_h['kind'])

  def open?(tracking) = CLOSED.include?(tracking.status) && tracking.motor2_state.to_h[FLAG] == true

  def during(tracking)
    return yield unless open?(tracking)

    before = [tracking.status, tracking.outcome.to_s]
    begin
      tracking.update_columns(status: 'active', scheduled_for: Motor2::InboxRouter::NO_ATTEMPTS.from_now, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      yield
    ensure
      close!(tracking, *before)
    end
  end

  # Sigue como estaba (no dijo que siempre no, ni pidió una persona): vuelve a cerrarse. También si se pausó porque una
  # persona ya le había escrito (Motor2::Reply#human_stepped_in?): la cita lograda no queda como «pausada».
  def close!(tracking, status = 'objective_met', outcome = nil)
    tracking.reload
    return unless %w[active paused].include?(tracking.status)
    return unless tracking.outcome.to_s.start_with?('Logrado:') || tracking.outcome.to_s == outcome

    tracking.update_columns(status: status, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Para el turno (Motor2::Runner): lo que ya pasó con este cliente.
  def turn_note(tracking)
    note = tracking&.motor2_state.to_h&.dig(NOTE)
    return '' if note.blank?

    "LO QUE YA PASÓ CON ESTE CLIENTE: #{note} Contesta sus dudas con LA FICHA y tus fuentes, corto. No le ofrezcas otra " \
      'cita ni le vuelvas a pedir que agende. Si quiere cambiar o cancelar la cita, o pide hablar con alguien, pásalo a una ' \
      'persona.'
  end
end
