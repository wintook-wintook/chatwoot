# frozen_string_literal: true

# Recordatorios de campaña (TrackingCampaigns::EventReminders y LastCall) — apartar a un contacto ANTES de mandarle
# el recordatorio: un UPDATE condicionado agrega la clase a motor2_state['event_reminders'] solo si no estaba. Si dos
# corridas se enciman (o una tarda más de los 10 min del job), solo la que lo apartó le escribe (2026-12-04).
#   TrackingCampaigns::ReminderClaim.call(tracking, 'day_before') → true | false
module TrackingCampaigns::ReminderClaim
  REMINDED_SQL = "COALESCE(motor2_state -> 'event_reminders', '[]'::jsonb) ? :kind"
  CLAIM_SQL = "motor2_state = jsonb_set(COALESCE(motor2_state, '{}'::jsonb), '{event_reminders}', " \
              "COALESCE(motor2_state -> 'event_reminders', '[]'::jsonb) || to_jsonb(:kind::text)), updated_at = :now"

  module_function

  # Se recarga para que lo que se guarde después en motor2_state no borre la marca.
  def call(tracking, kind)
    claimed = ContactTracking.where(id: tracking.id).where.not(REMINDED_SQL, kind: kind)
                             .update_all([CLAIM_SQL, { kind: kind, now: Time.current }]) == 1 # rubocop:disable Rails/SkipsModelValidations
    tracking.reload if claimed
    claimed
  end
end
