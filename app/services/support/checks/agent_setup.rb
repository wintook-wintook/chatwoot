# Soporte · primera respuesta de Dali (docs/dali_primera_respuesta_plan.md P1): cómo están armados los agentes IA, sin una conversación señalada.
# Antes solo se veía quién atiende cada bandeja: decía que todo estaba bien con una fuente borrada o una acción mal escrita. Sin IA.
#   Support::Checks::AgentSetup.new(account:, grant:, inboxes:, about: 'no levanta el caso').call → [Support::Finding]
#   1.0  lo mal escrito (el comprobador) · conversaciones con la copia anterior    2.0  fuentes y archivos que ya no tiene
#   los dos  ¿sabe hacer aquello de lo que se queja? (TurnReview::Abilities) · lo marcado en el Probador (TurnReview::TesterSummary)
# «fail» solo si se sabe de qué agente habla (es el único o lo nombró) y lo mal armado es de lo que se queja.
# Solo lee, solo a quien entra a Agentes IA, y solo agentes de las bandejas que ve.
class Support::Checks::AgentSetup
  AGENTS_MAX = 5
  LIVE = Support::Checks::AiAgent::LIVE
  KNOWLEDGE = /\bno\s+(?:\w+\s+){0,2}(?:sab|encuentr|tien|da\b|dan\b|d[ií]|le[ae])|precio|informaci|\bdatos?\b|\bhoja|\bdoc/i
  LACKS = /\bfalta|mejorar|no\s+(?:pudo|puede|supo)\s+contest/i
  AGENT_TALK = /\bmis?\s+(?:agentes?|bots?|asistentes?)\b|\bagentes?\s+(?:de\s+)?ia\b|\b(?:el|al)\s+bot\b/i
  WHY = /por\s?qu[eé]|\bno\b|sigue|\bmal\b|equivoc|\bfalta|mejorar/i

  def initialize(account:, grant:, inboxes:, about: nil)
    @account = account
    @grant = grant
    @inboxes = inboxes
    @about = about.to_s
  end

  def call
    found = @grant.allowed?('ai_agents') ? agents.flat_map { |agent| findings_of(agent) } : []
    return found if found.any? { |item| item.status == 'fail' } || !complaint?

    found + [ask_conversation]
  end

  private

  def complaint? = AGENT_TALK.match?(@about) && WHY.match?(@about)

  # Lo que pasó en un mensaje solo se sabe viendo ese mensaje.
  def ask_conversation
    Support::TurnReview.finding('none.need_conversation', 'unknown', 'Falta ver una conversación donde pasó',
                                detail: 'Sin ella no se sabe la causa: no digas que todo está bien.',
                                action: 'Pídele el número (o la liga) de una conversación donde el agente lo hizo mal; si no tiene una, que le ' \
                                        'haga esa pregunta en Agentes IA › Probador y marque la respuesta con 👎.')
  end

  def agents
    @agents ||= begin
      all = (attending + in_conversations).uniq(&:id)
      named = all.select { |agent| agent.name.to_s.length >= 3 && @about.downcase.include?(agent.name.downcase) }
      named.presence || all
    end.first(AGENTS_MAX)
  end

  def attending
    attendance = Support::AiAttendance.new(@account)
    @inboxes.to_a.flat_map { |inbox| attendance.agents_for(inbox).map(&:first) }
  end

  def live = ContactTracking.where(account_id: @account.id, inbox_id: @inboxes.map(&:id), status: LIVE)

  def in_conversations
    ids = live.where.not(tracking_template_id: nil).group(:tracking_template_id).order(Arel.sql('COUNT(*) DESC')).limit(AGENTS_MAX)
              .pluck(:tracking_template_id)
    @account.tracking_templates.where(id: ids, archived_at: nil).sort_by { |agent| ids.index(agent.id) }
  end

  def findings_of(agent)
    turn = Support::TurnReview::Unpointed.new(@account, agent, about: @about)
    setup = turn.engine == '2' ? Support::TurnReview::SetupTwo : Support::TurnReview::SetupOne
    found = [(old_copies(agent) if turn.engine == '1'), *setup.new(turn).call, *Support::TurnReview::Abilities.for(turn).call,
             *tester_summary(agent), *unanswered(agent)].compact
    found.map { |item| about_agent(item, agent) }
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'job', level: 'warning', place: self.class.name)
    Rails.logger.error("[Support::Checks::AgentSetup] agente #{agent.id}: #{e.class} #{e.message}")
    [Support::TurnReview.finding('none.step_unavailable', 'unknown', "No se pudo revisar cómo está armado «#{agent.name}»")]
  end

  # Lo que ya se marcó en el Probador (A2). Con sus permisos: solo quien cambia agentes ve las causas.
  def tester_summary(agent) = @grant.writable?('ai_agents') ? Support::TurnReview::TesterSummary.new(agent).call : []

  # A1: solo si pregunta qué le falta o se queja de lo que sabe; hay que leer sus respuestas de la semana.
  def unanswered(agent) = LACKS.match?(@about) || KNOWLEDGE.match?(@about) ? Support::TurnReview::Unanswered.new(agent).call : []

  def about_agent(item, agent)
    title = item.title.include?("«#{agent.name}»") ? item.title : "«#{agent.name}»: #{item.title}"
    Support::Finding.new(code: item.code, status: status_of(item), title: title, detail: item.detail, action: item.action, where: item.where)
  end

  def status_of(item)
    return 'warn' if item.status == 'fail' && !agents.one?
    return 'fail' if agents.one? && item.code == 'agent_turn.setup.source_gone' && KNOWLEDGE.match?(@about)

    item.status
  end

  # El seguimiento contesta con la copia del Entrenamiento de cuando empezó.
  def old_copies(agent)
    now = agent.complementary_prompt.to_s.strip
    copies = live.where(tracking_template_id: agent.id).where("BTRIM(COALESCE(complementary_prompt, ''), E' \\n\\r\\t') NOT IN ('', ?)", now)
    count = copies.count
    return if count.zero?

    Support::TurnReview.finding('setup.stale_copy', Support::TurnReview::SetupOne::CHANGED.match?(@about) ? 'fail' : 'warn',
                                "#{count} #{count == 1 ? 'conversación sigue' : 'conversaciones siguen'} con una versión anterior de «#{agent.name}»",
                                detail: 'Los cambios al agente solo valen en las conversaciones que empiezan después; las que ya estaban en curso ' \
                                        'contestan como antes.',
                                action: 'En las conversaciones en curso, termina el seguimiento y asígnales otra vez el agente.',
                                where: 'Agentes IA › Seguimientos')
  end
end
