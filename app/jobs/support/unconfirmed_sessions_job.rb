# Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): cada noche, las revisiones que nadie dijo cómo terminaron en
# SupportSession::CONFIRM_WITHIN (3 días) pasan a «sin confirmar»: no cuentan como resueltas. Si después dice «Ya quedó», se resuelven.
class Support::UnconfirmedSessionsJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    now = Time.current
    # rubocop:disable Rails/SkipsModelValidations -- una sola instrucción: no pisa a quien la esté cerrando
    SupportSession.open_sessions.where(updated_at: ...SupportSession::CONFIRM_WITHIN.ago)
                  .update_all(status: 'unconfirmed', closed_at: now, updated_at: now)
    # rubocop:enable Rails/SkipsModelValidations
  end
end
