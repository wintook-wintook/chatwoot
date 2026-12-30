# Soporte · diagnóstico de una conversación (docs/soporte_diagnostico_conversacion_plan.md): «revisa la #407, el agente
# contestó mal / no le llegó / no se asignó». La falla puede estar en cualquier cosa que tocó esa conversación, así que
# se revisa todo junto y cada hallazgo dice de dónde viene:
#   la conversación   estado, a quién está asignada, si el cliente espera respuesta, ventana de 24 h, cliente bloqueado
#   sus mensajes      los que no salieron y por qué (Support::Checks::Messages)
#   el agente IA      quién la atiende, qué lo calló, si contestó (Support::Checks::AgentTurn)
#   la campaña        si viene de una: su estado y qué pasó con este contacto (Support::Checks::Campaigns)
#   automatizaciones  las que corrieron ahí, las que fallaron y las que no se cumplieron (Support::AutomationLog)
#   el canal          los problemas de su bandeja, a fondo (Support::Checks::Channels)
#   la cita y los casos que salieron de ella
#   el embudo         si preguntó por él, por qué no entró o no avanzó (Support::Checks::Rules::Funnel); si no, solo dónde está
#   Support::Checks::Conversation.new(account:, user:, grant:, zone:).call(conversation: 407, about: 'no entró a mi embudo')
# Solo si la persona ve esa conversación. Una parte que truena o a la que no tiene permiso no tumba a las demás.
class Support::Checks::Conversation # rubocop:disable Metrics/ClassLength -- una parte por cada cosa que toca la conversación
  DAYS = 30
  WAITING_AFTER = 3.minutes
  BROKEN = %w[invalid error].freeze
  PARTS = %i[state visibility scheduled funnel messages ai_agent campaign automations channel appointment cases].freeze
  HIDDEN_TOPIC = /no (?:me |nos |la |lo )*(?:aparece|sale en|ve[mo]|encuentr)|desapareci|dónde est[áa]/i
  SCHEDULED_TOPIC = /programad|programé|recordatorio/i
  AGENT_TOPIC = /\bagentes?\b|\bia\b|\bbot\b|contest|respond|\{\{/i
  FUNNEL_TOPIC = /embudo|oportunidades|kanban|pipeline|prospecto/i
  # Del diagnóstico de la campaña, lo que afecta a cualquiera de sus conversaciones (no los totales de envíos y omitidos).
  CAMPAIGN_CODES = /\Acampaign\.(?:saved|paused_|window_closed|no_inbox|template_not_approved)/

  def initialize(account:, user:, grant:, zone: Time.zone)
    @scope = { account: account, user: user, grant: grant, zone: zone }
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  # about: lo que dijo que falla, para revisar a fondo esa parte.
  # message: el mensaje señalado (su id), si lo dijo.
  def call(conversation:, about: nil, message: nil)
    @message_id = message
    @about = about.to_s
    @funnel_asked = FUNNEL_TOPIC.match?(about.to_s)
    @conversation = find(conversation)
    findings = PARTS.flat_map { |part| part_findings(part) }.compact
    findings << unproven if @about.present? && findings.none? { |item| item.problem? || item.code.start_with?('agent_turn.none.') }
    Support::Report.new(check: 'conversation', target: "Conversación ##{@conversation.display_id}", findings: findings)
  end

  # Sin esto contaba lo que estaba bien y de ahí suponía una causa.
  def unproven
    finding('unproven', 'unknown', 'No encontré la causa', detail: 'Si dijo qué falló, no la supongas: di que no la encontraste.',
                                                           action: 'Levanta un caso a soporte para revisarlo a fondo.')
  end

  # La que ve en pantalla: su rol y sus bandejas.
  def find(number)
    digits = number.to_s[/\d+/] || raise(ArgumentError, 'Falta el número de la conversación (#123) o su liga: pídeselo.')
    visible = @grant.conversations(@account.conversations)
    visible = visible.where(inbox_id: InboxMember.where(user_id: @user.id).select(:inbox_id)) unless @grant.admin?
    visible.find_by(display_id: digits) ||
      Support::TesterTalks.find(account: @account, user: @user, grant: @grant, number: digits) ||
      raise(ArgumentError, "No encontré la conversación ##{digits} o no la tiene a la vista.")
  end

  private

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def part_findings(part)
    Array(send(part))
  rescue ArgumentError
    [] # sin permiso para esa parte
  rescue StandardError => e
    Rails.logger.error("[Support::Checks::Conversation] #{part} conversación #{@conversation.id}: #{e.class} #{e.message}")
    [finding("#{part}_unavailable", 'unknown', "No se pudo revisar: #{part.to_s.humanize}")]
  end

  def finding(key, status, title, **) = Support::Finding.new(code: "conversation.#{key}", status: status, title: title, **)

  # El hallazgo de otra revisión, diciendo de dónde viene; conserva su código (soluciones aprendidas) y su arreglo.
  def from(source, item)
    Support::Finding.new(code: item.code, status: item.status, title: "#{source}: #{item.title}", fix: item.fix, signature: item.signature,
                         detail: item.detail, action: item.action, where: item.where)
  end

  # ---- la conversación ----
  def state
    status = Support::AccountFacts::CONVERSATION_STATUS[@conversation.status]
    owner = @conversation.assignee ? "asignada a #{@conversation.assignee.name}" : 'sin asignar'
    team = @conversation.team && "equipo #{@conversation.team.name}"
    [finding('state', 'ok', "Está #{status}, #{[owner, team].compact.join(', ')}", detail: "Bandeja «#{@conversation.inbox.name}»."),
     blocked, window, waiting]
  end

  def blocked
    return unless @conversation.contact&.try(:blocked)

    finding('contact_blocked', 'warn', 'El cliente está bloqueado', detail: 'Mientras lo esté, sus mensajes no entran.',
                                                                    action: 'Desbloquéalo desde su ficha si no debía estarlo.')
  end

  def window
    return if @conversation.can_reply?

    finding('window_closed', 'warn', 'Ya no se le puede escribir libremente',
            detail: 'Pasó el tiempo que da el canal desde el último mensaje del cliente (24 horas en WhatsApp).',
            action: 'En WhatsApp mándale una plantilla aprobada; en los demás, espera a que vuelva a escribir.')
  end

  def waiting
    last = @conversation.messages.where(private: false).where.not(message_type: :activity).reorder(id: :desc).first
    return unless last&.incoming? && last.created_at < WAITING_AFTER.ago && !@conversation.resolved?

    finding('waiting', 'warn', "El cliente espera respuesta desde el #{at(last.created_at)}",
            detail: @conversation.assignee ? nil : 'Y nadie la tiene asignada.')
  end

  # ---- lo que revisan las demás ----
  def messages
    Support::Checks::Messages.new(**@scope).call(days: DAYS, conversation_id: @conversation.display_id).problems.map { |item| from('Mensajes', item) }
  end

  def ai_agent
    # Lo comprobado de ese turno, siempre; las sospechas, solo si se queja del agente (serían ruido en «no se asignó»).
    findings = Support::Checks::AgentTurn.new(**@scope).call(conversation_id: @conversation.display_id, message_id: @message_id, about: @about,
                                                             guesses: @message_id.present? || AGENT_TOPIC.match?(@about)).findings
    return without_agent if (@funnel_asked || by_people?) && findings.any? { |item| item.code == 'ai_agent.conversation.no_agent' }

    findings.map { |item| from('Agente IA', item) }
  end

  def without_agent
    title = by_people? ? 'Agente IA: ninguno la atiende; la lleva una persona del equipo' : 'Agente IA: ninguno la atiende'
    detail = 'Solo es una falla si esperabas que contestara la IA.'
    detail += ' No tiene que ver con entrar al embudo.' if @funnel_asked
    finding('by_people', 'ok', title, detail: detail)
  end

  # F5: «no me aparece en la lista» y «no salió el programado», solo si pregunta por eso.
  def visibility
    Support::Checks::Visibility.new(**@scope).call(conversation: @conversation.display_id).findings if HIDDEN_TOPIC.match?(@about)
  end

  def scheduled
    Support::Checks::Scheduled.new(**@scope).call(conversation: @conversation.display_id).findings if SCHEDULED_TOPIC.match?(@about)
  end

  # Culpaba a la falta de agente IA de que no entrara al embudo: nada miraba el embudo (banco F0, 23/12/2026).
  def funnel
    return funnel_findings if @funnel_asked && @grant.allowed?('sales')
    return finding('funnel_no_access', 'unknown', 'Embudo: tu rol no entra a Oportunidades') if @funnel_asked

    funnel_findings.select { |item| item.code == 'rules.funnel.here' } if @conversation.kanban_type_process_id
  end

  def funnel_findings
    Support::Checks::Rules::Funnel.new(**@scope).call(conversation: @conversation.display_id).findings.map { |item| from('Embudo', item) }
  end

  def by_people? = @conversation.assignee.present? || @conversation.resolved?

  def channel
    source = "Canal «#{@conversation.inbox.name}»"
    problems = Support::Checks::Channels.new(**@scope).call(inbox_id: @conversation.inbox_id).problems
    return finding('channel_ok', 'ok', "#{source}: sin problemas a la vista") if problems.empty?

    problems.map { |item| from(source, item) }
  end

  # ---- campaña ----
  def trackings = @trackings ||= ContactTracking.where(conversation_id: @conversation.id).order(created_at: :desc).limit(5).to_a

  def campaign
    tracking = trackings.find(&:tracking_campaign_id)
    return if tracking.nil?

    source = "Campaña «#{tracking.tracking_campaign.name}»"
    [contact_in_campaign(source, tracking), *campaign_problems(source, tracking)]
  end

  def contact_in_campaign(source, tracking)
    if tracking.last_error.present?
      error = tracking.last_error.sub(/\AMeta\s+/, '')
      base = Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(@conversation.inbox), error: error)
      return finding('campaign_contact_failed', 'fail', "#{source}: a este contacto no le llegó. #{base.title}",
                     detail: base.detail, action: base.action)
    end

    state = Support::Checks::AiAgent::ENDED[tracking.status]
    detail = if state then "Su seguimiento #{state}."
             elsif tracking.status == 'paused' then 'Su seguimiento está en pausa.'
             elsif tracking.scheduled_for&.future? then "El siguiente mensaje sale el #{at(tracking.scheduled_for)}."
             end
    finding('campaign_contact', 'ok', "#{source}: esta conversación es parte de ella", detail: detail)
  end

  def campaign_problems(source, tracking)
    return [] unless @grant.allowed?('campaigns')

    Support::Checks::Campaigns.new(**@scope).call(campaign_id: tracking.tracking_campaign_id).problems
                              .select { |item| item.code.match?(CAMPAIGN_CODES) }.map { |item| from(source, item) }
  end

  # ---- automatizaciones (solo el Administrador las ve) ----
  def automations
    return finding('automations_admin_only', 'unknown', 'Automatizaciones: solo las puede revisar un Administrador') unless @grant.admin?

    broken, fine = automation_runs.partition { |_rule, run| run['failures'].present? || BROKEN.include?(run['result']) }
    broken.map { |rule, run| broken_automation(rule, run) } + [ran(fine), not_met(fine)]
  end

  # [[regla, su última ejecución en esta conversación], …]
  def automation_runs
    @account.automation_rules.where(active: true).filter_map do |rule|
      run = Support::AutomationLog.read(rule.id).find { |entry| entry['conversation_id'] == @conversation.id }
      [rule, run] if run
    end
  end

  def words = @words ||= Support::AutomationWords.new(@account)

  def broken_automation(rule, run)
    failures = Array(run['failures']).map { |failure| "«#{words.action('action_name' => failure['action'])}»: #{failure['error']}" }
    finding('automation_failed', 'fail', "Automatización «#{rule.name}»: falló en esta conversación",
            detail: failures.join(' · ').presence || 'Sus condiciones dieron error.',
            action: 'Revisa esa acción (que el agente, equipo, etiqueta, campaña o agente IA todavía exista).', where: words.where(rule))
  end

  def ran(runs)
    names = runs.select { |_rule, run| run['result'] == 'matched' }.map { |rule, _run| "«#{rule.name}»" }
    finding('automations_ran', 'ok', "Automatizaciones que corrieron aquí: #{names.join(', ')}") if names.any?
  end

  # Cuál condición no se cumple hoy: es lo que explica «no se asignó», «no puso la etiqueta».
  def not_met(runs)
    lines = runs.select { |_rule, run| run['result'] == 'no_match' }.first(5).map do |rule, _run|
      failing = words.failing(rule, @conversation).map { |hash| words.condition(hash) }
      "«#{rule.name}»#{" (hoy no se cumple: #{failing.join('; ')})" if failing.any?}"
    end
    finding('automations_not_met', 'ok', 'Automatizaciones que no se cumplieron aquí', detail: lines.join(' · ')) if lines.any?
  end

  # ---- cita y casos ----
  def appointment
    tracking = trackings.find(&:appointment_at)
    return if tracking.nil?
    return finding('appointment', 'ok', "Cita agendada para el #{at(tracking.appointment_at)}") if tracking.appointment_event_id.present?
    return finding('appointment', 'ok', "Cita para el #{at(tracking.appointment_at)}, sin calendario conectado") if
      tracking.calendar_integration_ids.blank?

    finding('appointment_not_in_calendar', 'warn', "La cita del #{at(tracking.appointment_at)} no tiene evento en Google Calendar",
            action: 'Revisa que el calendario siga conectado y crea el evento a mano si hace falta.')
  end

  def cases
    tickets = @grant.case_tickets(@account.case_tickets).where(conversation_id: @conversation.id).limit(5)
    folios = tickets.map { |ticket| ticket.folio || "##{ticket.id}" }
    finding('cases', 'ok', "Casos que salieron de aquí: #{folios.join(', ')}") if folios.any?
  end
end
