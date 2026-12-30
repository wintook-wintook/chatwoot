# Agente de soporte · capa ① agente IA (docs/agente_soporte_plan.md F5): «mi agente IA no contesta», «¿por qué no
# contestó en la #123?», «¿qué agente atiende Ventas?».
#   Support::Checks::AiAgent.new(account:, user:, grant:, zone:).call                        → la IA de la cuenta + quién atiende cada bandeja
#   …call(about: 'no levanta el caso')                                                    → además, cómo están armados (Support::Checks::AgentSetup)
#   …call(inbox_id: 4)                                                                      → quién atiende esa bandeja
#   …call(conversation_id: 123)                                                             → por qué contestó o no (el número que ve, #123)
#
# Lo que revisa es lo mismo que decide si la IA contesta (Message#analyze_for_active_trackings y los motores):
#   la IA de la cuenta (su OpenAI o la de cortesía, Kontrolya::AiCourtesy; la falla guardada, Kontrolya::AiHealth) ·
#   campaña pausada (TrackingCampaigns::Silence) · el cliente pidió no ser contactado · un vendedor ya lo atendió ·
#   el seguimiento de la conversación (estado, <PENDIENTE:> sin llenar) · el agente 2.0 que atiende la bandeja (y si
#   una persona ya escribió: se hace a un lado) · las automatizaciones que asignan un agente 1.0 · la última respuesta
#   y su traza (AgentTester::Trace).
# Solo bandejas y conversaciones que la persona ve.
class Support::Checks::AiAgent
  AGENT_WHERE = 'Agentes IA › «%<name>s»'.freeze
  AUTOMATION_WHERE = 'Configuración › Automatización'.freeze
  LIVE = %w[pending scheduled active paused].freeze
  ENDED = { 'completed' => 'se completó', 'cancelled' => 'se canceló', 'failed' => 'falló' }.freeze
  TRACE_LINES = 8
  # Al último mensaje del cliente se le da este tiempo para contestar antes de decir que no tuvo respuesta.
  REPLY_GRACE = 3.minutes

  # ¿Ese mensaje lo escribió un agente IA?
  def self.ai_reply?(message)
    attrs = message.content_attributes.to_h
    attrs['motor2'].present? || attrs['traza'].present? || attrs['sentiment_auto_reply'].to_s == 'true' || attrs['ai_agent'].to_s == 'true'
  end

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(conversation_id: nil, inbox_id: nil, about: nil)
    findings = Support::AiAccountStatus.findings(@account)
    if conversation_id.present?
      conversation = visible_conversation(conversation_id)
      findings.concat(conversation_findings(conversation))
      return report("Conversación ##{conversation.display_id}", findings)
    end
    return inbox_report(inbox_id, findings, about) if inbox_id.present?

    inboxes = visible_inboxes.order(:name).to_a
    report('Tus agentes IA', findings + setup_findings(inboxes, about) + inboxes.flat_map { |each| inbox_findings(each, short: true) })
  end

  private

  def inbox_report(inbox_id, findings, about)
    inbox = visible_inboxes.find_by(id: inbox_id) || raise(ArgumentError, 'Esa bandeja no existe o no estás en ella.')
    report("Agente IA de «#{inbox.name}»", findings + setup_findings([inbox], about) + inbox_findings(inbox))
  end

  # Sin saber de qué se queja, solo quién atiende.
  def setup_findings(inboxes, about)
    return [] if about.blank?

    Support::Checks::AgentSetup.new(account: @account, grant: @grant, inboxes: inboxes, about: about).call
  end

  def attendance = @attendance ||= Support::AiAttendance.new(@account)
  def report(target, findings) = Support::Report.new(check: 'ai_agent', target: target, findings: findings.compact)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def agent_where(template) = format(AGENT_WHERE, name: template.name)

  def visible_inboxes
    @grant.admin? ? @account.inboxes : @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  def visible_conversation(display_id)
    scope = @grant.conversations(@account.conversations).where(inbox_id: visible_inboxes.select(:id))
    scope.find_by(display_id: display_id) ||
      Support::TesterTalks.find(account: @account, user: @user, grant: @grant, number: display_id) ||
      raise(ArgumentError, 'No encontré esa conversación o no la tienes a la vista.')
  end

  # ---- quién atiende una bandeja ----
  # 2.0: el agente prendido que la atiende. 1.0: las automatizaciones activas que asignan un agente en esa bandeja.
  def inbox_findings(inbox, short: false)
    agents = attendance.agents_for(inbox)
    return [nobody_finding(inbox, short)] if agents.empty?

    agents.uniq { |template, _| template.id }.flat_map { |template, how| agent_findings(inbox, template, how, short) }
  end

  def nobody_finding(inbox, short)
    return Support::Finding.new(code: 'ai_agent.inbox.nobody', status: 'ok', title: "«#{inbox.name}»: ningún agente IA la atiende") if short

    Support::Finding.new(code: 'ai_agent.inbox.nobody', status: 'warn', title: "«#{inbox.name}»: ningún agente IA la atiende",
                         detail: 'La IA solo contesta en las conversaciones a las que se le asigna un agente.',
                         action: 'Prende un agente para esta bandeja, o crea una automatización que le asigne un agente ' \
                                 'a las conversaciones nuevas.',
                         where: "Agentes IA · #{AUTOMATION_WHERE}")
  end

  def agent_findings(inbox, template, how, short)
    findings = [Support::Finding.new(code: 'ai_agent.inbox.agent', status: 'ok', title: "«#{inbox.name}»: #{how} «#{template.name}»")]
    findings << pending_finding(template, template.name) if ContactTrackings::PendingSetup.blocked?(template)
    short ? [findings.max_by { |finding| Support::Finding::STATUSES.index(finding.status) }] : findings
  end

  def pending_finding(record, name)
    template = record.is_a?(TrackingTemplate) ? record : record.tracking_template
    Support::Finding.new(code: 'ai_agent.agent.pending_setup', status: 'fail', title: "«#{name}» tiene datos sin llenar y no contesta",
                         detail: "Le falta: #{ContactTrackings::PendingSetup.labels(record)}.",
                         action: 'Llénalos en la pestaña «Configurar» del agente.', where: template && agent_where(template))
  end

  # ---- una conversación ----
  def conversation_findings(conversation)
    [silence_finding(conversation) || attendant_findings(conversation), last_reply_finding(conversation)].flatten.compact
  end

  # Lo que calla a la IA en toda la conversación, sin importar el agente.
  def silence_finding(conversation)
    if TrackingCampaign.silences_conversation?(conversation.id)
      return Support::Finding.new(code: 'ai_agent.conversation.campaign_paused', status: 'fail',
                                  title: 'La campaña de esta conversación calló a la IA',
                                  detail: 'Está en pausa, o se terminó con «que la IA deje de contestar»: ' \
                                          'sus conversaciones las atiende una persona.',
                                  action: 'Si está en pausa, reanúdala para que la IA vuelva a contestar.', where: 'Agentes IA › Campañas')
    end
    contact = conversation.contact
    if contact&.opted_out?
      return Support::Finding.new(code: 'ai_agent.conversation.opted_out', status: 'warn',
                                  title: "El cliente pidió no ser contactado (#{at(contact.opted_out_at)})",
                                  detail: 'Se cancelaron sus seguimientos: la IA ya no le escribe.')
    end
    return unless TrackingCampaigns::HandoffAttention.seller_owns?(conversation)

    Support::Finding.new(code: 'ai_agent.conversation.seller_owns', status: 'ok', title: 'Un vendedor ya atendió esta conversación',
                         detail: 'Desde que una persona la atendió, la IA se hace a un lado. Es lo esperado.')
  end

  def attendant_findings(conversation)
    tracking = ContactTracking.where(conversation_id: conversation.id).order(created_at: :desc).first
    return tracking_findings(tracking) if tracking

    principal = Motor2::InboxRouter.principal(@account.id, conversation.inbox_id, contact: conversation.contact)
    return inbox_agent_findings(conversation, principal) if principal

    Support::Finding.new(code: 'ai_agent.conversation.no_agent', status: 'fail', title: 'Esta conversación no tiene un agente IA',
                         detail: 'La IA solo contesta cuando un agente atiende la bandeja o una automatización le asigna uno ' \
                                 "a la conversación, y en «#{conversation.inbox.name}» no pasó.",
                         action: 'Prende un agente para esa bandeja o crea la automatización; las conversaciones nuevas ya lo tendrán.',
                         where: "Agentes IA · #{AUTOMATION_WHERE}")
  end

  def tracking_findings(tracking)
    template = tracking.tracking_template
    name = template&.name || 'el agente'
    findings = [tracking_state_finding(tracking, template, name)]
    findings << pending_finding(tracking, name) if ContactTrackings::PendingSetup.blocked?(tracking)
    findings
  end

  def tracking_state_finding(tracking, template, name)
    two = Motor2.on?(template)
    if tracking.status == 'paused' && two
      Support::Finding.new(code: 'ai_agent.conversation.paused', status: 'warn', title: "El seguimiento de «#{name}» está en pausa",
                           detail: 'En pausa, la conversación la atiende una persona y la IA no contesta.',
                           action: 'Reanúdalo si quieres que la IA vuelva a contestar.', where: 'Agentes IA › Seguimientos')
    elsif LIVE.include?(tracking.status) || (two && Motor2.tracking_for(Struct.new(:conversation_id).new(tracking.conversation_id)))
      Support::Finding.new(code: 'ai_agent.conversation.agent', status: 'ok', title: "La atiende «#{name}»")
    else
      Support::Finding.new(code: 'ai_agent.conversation.ended', status: 'warn',
                           title: "El seguimiento de «#{name}» ya terminó (#{ENDED.fetch(tracking.status, tracking.status)})",
                           detail: 'Con el seguimiento terminado la IA ya no contesta aquí.')
    end
  end

  def inbox_agent_findings(conversation, template)
    if Motor2::InboxRouter.for_people?(conversation)
      return Support::Finding.new(code: 'ai_agent.conversation.person_wrote', status: 'ok',
                                  title: "Una persona del equipo ya escribió aquí: «#{template.name}» se hace a un lado",
                                  detail: 'El agente contesta solo las conversaciones que nadie del equipo ha atendido. Es lo esperado.')
    end

    findings = [Support::Finding.new(code: 'ai_agent.conversation.agent', status: 'ok', title: "La atiende «#{template.name}»")]
    findings << pending_finding(template, template.name) if ContactTrackings::PendingSetup.blocked?(template)
    findings
  end

  # El último mensaje del cliente: si la IA lo contestó, con su traza; si no, se dice.
  def last_reply_finding(conversation)
    last_in = conversation.messages.where(message_type: :incoming).reorder(created_at: :desc).first
    return unless last_in

    reply = conversation.messages.where(message_type: :outgoing, created_at: last_in.created_at..).reorder(:created_at)
                        .limit(10).find { |message| ai_reply?(message) }
    return replied_finding(reply) if reply
    return if last_in.created_at > REPLY_GRACE.ago

    Support::Finding.new(code: 'ai_agent.conversation.unanswered', status: 'warn',
                         title: "El último mensaje del cliente (#{at(last_in.created_at)}) no tuvo respuesta de la IA",
                         detail: 'Si arriba todo está bien, puede ser una falla nuestra.')
  end

  def ai_reply?(message) = self.class.ai_reply?(message)

  def replied_finding(reply)
    lines = AgentTester::Trace.lines(AgentTester::Trace.normalize(reply.content_attributes.to_h), account: @account).first(TRACE_LINES)
    Support::Finding.new(code: 'ai_agent.conversation.replied', status: 'ok', title: "La IA contestó el #{at(reply.created_at)}",
                         detail: lines.join(' · ').presence)
  rescue StandardError
    Support::Finding.new(code: 'ai_agent.conversation.replied', status: 'ok', title: "La IA contestó el #{at(reply.created_at)}")
  end
end
