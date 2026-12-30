# Soporte: configuración o código · G4 (docs/soporte_configuracion_o_codigo_plan.md §5): investiga sola un caso que Dali levantó sin saber la causa.
#   Support::AutoInvestigation.start(session)            después de levantar el caso (Support::Escalation#raise!); nunca lo tumba
#   Support::AutoInvestigation.start(session, ticket: t)  el caso «Falla nuestra» de un error del servidor (Support::Escalation#automatic!)
# Apagada de fábrica: Súper Administrador › Configuración › «Investigador de soporte». Una por caso, con su propio tope al día además de los de
# SupportInvestigation. Las automáticas son las que nadie pidió (requested_by nil).
class Support::AutoInvestigation
  ENABLED = 'SUPPORT_AUTO_INVESTIGATE'.freeze
  DAILY = 'SUPPORT_AUTO_INVESTIGATE_DAILY'.freeze
  DEFAULT_DAILY = 20
  # Se sabe que es nuestro, no por qué: es cuando más sirve leer el código. Un error del servidor tiene su propio caso.
  OURS = /\Aagent_turn\.ours\.(?:internal_error|file_not_sent)\z/
  WAIT = 1.minute # el caso puede seguir en la transacción de la plática

  # «fail» es causa comprobada; lo demás son sospechas o vistazos. Lo nuestro sin explicar no cuenta como causa.
  def self.known_cause?(session)
    failed = session.causes.select { |finding| finding['status'] == 'fail' }
    failed.any? && failed.none? { |finding| finding['code'].match?(OURS) }
  end

  class << self
    def enabled? = ActiveModel::Type::Boolean.new.cast(GlobalConfigService.load(ENABLED, nil)) == true
    def daily = (GlobalConfigService.load(DAILY, nil).presence || DEFAULT_DAILY).to_i.clamp(0, 200)
    def today = SupportInvestigation.where(requested_by_id: nil, created_at: Time.current.beginning_of_day..).count

    def start(session, ticket: nil)
      new(session, ticket: ticket).start if enabled?
    rescue StandardError => e
      Support::InternalErrors.record(e, source: 'job', level: 'warning', place: name)
      Rails.logger.error("[investigador] automática, revisión #{session.id}: #{e.class}")
      nil
    end
  end

  def initialize(session, ticket: nil)
    @session = session
    @fault = ticket.present?
    @ticket = ticket || session.case_ticket
  end

  def start
    return if @ticket.nil? || known_cause? || from_chat? || SupportInvestigation.exists?(case_ticket_id: @ticket.id)
    return over_limit if self.class.today >= self.class.daily

    investigation = SupportInvestigation.start!(case_ticket: @ticket)
    Support::InvestigateJob.set(wait: WAIT).perform_later(investigation)
    investigation
  rescue Support::Investigator::LimitReached
    over_limit
  end

  private

  # Ya se investigó en la plática (docs/dali_investiga_en_la_platica_plan.md): el caso trae su nota.
  def from_chat? = !@fault && SupportInvestigation.exists?(support_session_id: @session.id)

  def known_cause? = !@fault && self.class.known_cause?(@session)

  def over_limit
    Support::Escalation.in_portal_locale { @ticket.add_internal_note!(content: I18n.t('support.investigator.auto.limit')) }
    nil
  end
end
