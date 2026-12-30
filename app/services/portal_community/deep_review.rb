# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): cuándo se investiga a fondo desde el chat. Lo pide el modelo
# o el código (I6); aquí se decide si toca (D3 y D4). Se prende en Centro de ayuda › Comunidad › Investigar (community['deep_review']);
# apagado de fábrica.
#   PortalCommunity::DeepReview.new(session).start → SupportInvestigation, o { error: } para el modelo
#   PortalCommunity::DeepReview.run(investigation)         → a correr, ya guardado el mensaje que avisa
class PortalCommunity::DeepReview
  WAIT_MAX = 2.minutes # D6: si no ha terminado, pasa a una persona y sigue

  def self.run(investigation)
    Support::InvestigateJob.set(queue: :medium).perform_later(investigation)
    Support::InvestigationTimeoutJob.set(wait: WAIT_MAX).perform_later(investigation)
  end

  def initialize(session)
    @session = session
  end

  # unrelated: lo que se encontró no explica lo que cuenta (PortalCommunity::CauseCheck).
  def start(unrelated: false)
    return refuse('Primero revisa con support_check.') unless reviewed?
    return refuse('La revisión ya trajo la causa: explícasela.') unless unrelated || !Support::AutoInvestigation.known_cause?(@session)
    return refuse('Este problema ya se investigó a fondo. Ofrécele pasarlo a una persona.') if investigated?

    SupportInvestigation.start_from_chat!(@session)
  rescue Support::Investigator::LimitReached, Support::Investigator::Denied, Support::Investigator::NotReady => e
    Rails.logger.warn("[investigador] plática, revisión #{@session.id}: #{e.message}")
    refuse('Ahora no se puede revisar a fondo. Dile lo que sí revisaste y ofrécele pasarlo a una persona.')
  end

  # Hay una revisión abierta y todavía no se investiga.
  def possible? = reviewed? && !investigated?

  private

  # La revisión que dio error también cuenta: es cuando más hace falta (la etiqueta que se buscó como filtro, I6).
  def reviewed? = @session&.open?
  def investigated? = SupportInvestigation.exists?(support_session_id: @session.id)
  def refuse(reason) = { error: reason }
end
