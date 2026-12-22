# A5 (docs/agente_soporte_plan.md §10.2): activar la encuesta de satisfacción (CSAT) de una bandeja (F18). Solo el
# Administrador. Desde ahí, al resolver una conversación se le manda al cliente; se puede deshacer.
class Support::Fixes::EnableCsat < Support::Fixes::Base
  def allowed? = grant.admin? && inbox.present?
  def needed? = !inbox.csat_survey_enabled?
  def reversible? = true

  def preview
    { what: "Activar la encuesta de satisfacción (CSAT) en «#{inbox.name}»",
      change: 'Apagada → Encendida: al resolver una conversación se le manda al cliente', reversible: true }
  end

  def apply!
    inbox.update!(csat_survey_enabled: true)
    { before: { 'csat_survey_enabled' => false }, after: { 'csat_survey_enabled' => true } }
  end

  def undo!(before:, **) = inbox.update!(csat_survey_enabled: before['csat_survey_enabled'] == true)

  private

  def inbox = @inbox ||= account.inboxes.find_by(id: params['inbox_id'])
end
