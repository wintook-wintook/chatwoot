# frozen_string_literal: true

# Campañas con IA — el contacto ya lo logró (confirmó, se registró, compró, pagó) y vuelve a escribir: «¿hay
# estacionamiento?», «al final no voy a poder». El seguimiento ya estaba cerrado y nadie le contestaba (2026-12-14).
# Se abre solo para ese turno (Motor2::Reply) y, si sigue logrado, se vuelve a cerrar: no hay toques ni seguimiento corto.
# No aplica si lo pasó a una persona o agendó: ahí ya lo atiende alguien.
#
#   memoria: motor2_state['after_goal'] = true (Motor2::Functions::CampaignSellerOutcomes#achieved)
module Motor2::AfterGoal
  FLAG = 'after_goal'
  # Para Motor2.tracking_for: los cerrados que todavía contestan.
  SQL = "contact_trackings.status = 'objective_met' AND contact_trackings.motor2_state ->> 'after_goal' = 'true'"

  module_function

  def mark!(tracking)
    return unless tracking.tracking_campaign&.motor2?

    tracking.update_columns(motor2_state: tracking.motor2_state.to_h.merge(FLAG => true)) # rubocop:disable Rails/SkipsModelValidations
  end

  def open?(tracking) = tracking.status == 'objective_met' && tracking.motor2_state.to_h[FLAG] == true

  def during(tracking)
    return yield unless open?(tracking)

    begin
      tracking.update_columns(status: 'active', scheduled_for: Motor2::InboxRouter::NO_ATTEMPTS.from_now, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      yield
    ensure
      close!(tracking)
    end
  end

  # Sigue logrado (no dijo que siempre no, ni pidió una persona).
  def close!(tracking)
    return unless tracking.reload.status == 'active' && tracking.outcome.to_s.start_with?('Logrado:')

    tracking.update_columns(status: 'objective_met', updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
