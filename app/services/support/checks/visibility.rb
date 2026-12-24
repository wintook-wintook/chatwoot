# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md): «no me aparece la conversación #N», «no veo un caso», «mi filtro sale
# vacío». Las mismas reglas de la lista (ConversationFinder, Access::Grant y los filtros guardados), contra ESE registro:
#   conversation   existe · su bandeja · su rol · el estado que muestra su lista · «En campaña» · el filtro que nombró
#   ticket         existe · el área de su rol · de quién es · su pestaña y su estado
#   view           con una conversación, cuál condición la deja fuera; sola, cuál la deja vacía o ya no existe
#   Support::Checks::Visibility.new(account:, user:, grant:, zone:).call(conversation: 407, ticket: nil, view: 'Urgentes')
# De lo que no ve solo se dice por qué, nunca de quién es, de qué bandeja ni qué trae.
class Support::Checks::Visibility
  STATUS = { 'open' => 'Abiertas', 'resolved' => 'Resueltas', 'pending' => 'Pendientes', 'snoozed' => 'Pospuestas', 'all' => 'Todas' }.freeze
  CLASSES = { 'support' => 'Servicio', 'commercial' => 'Ventas', 'work_order' => 'Órdenes de trabajo', 'project' => 'Proyectos' }.freeze
  AREAS = { 'sales' => 'Ventas', 'service' => 'Servicio' }.freeze
  LIST = 'Conversaciones › el filtro de arriba de la lista'.freeze
  ONLY_ADMINS = 'La pestaña «En campaña» solo la ven Administradores y Supervisores'.freeze
  MISSING = 'Falta saber qué no le aparece: pídele el número de la conversación, el folio del caso o el nombre del filtro.'.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(conversation: nil, ticket: nil, view: nil)
    @view = Support::Checks::SavedView.new(view, account: @account, user: @user, grant: @grant) if view.present?
    findings = subject_findings(conversation, ticket) || raise(ArgumentError, MISSING)

    Support::Report.new(check: 'visibility', target: @target, findings: findings.compact)
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "visibility.#{key}", status: status, title: title, **)

  def subject_findings(conversation, ticket)
    return conversation_findings(conversation) if conversation.present?
    return ticket_findings(ticket) if ticket.present?

    return unless @view

    @target = "El filtro «#{@view.name}»"
    @view.findings
  end

  # ---- una conversación ----
  def conversation_findings(number)
    digits = number.to_s[/\d+/]
    @target = "Por qué no aparece la conversación ##{digits}"
    @conversation = @account.conversations.find_by(display_id: digits)
    return [missing('conversation', "La conversación ##{digits}")] unless @conversation

    hidden = hidden_finding
    return [hidden] if hidden

    out = [status_finding, campaign_finding, @view&.leaves_out(@conversation)].compact
    [where_finding(out)] + out
  end

  def missing(kind, name)
    finding("#{kind}.missing", 'fail', "#{name} no existe en esta empresa", detail: 'Se borró, el número es otro o es de otra de tus empresas.',
                                                                            action: 'Revisa el número y que estés en la empresa correcta.')
  end

  # Lo que no puede ver con su usuario.
  def hidden_finding
    return internal if InternalChannel::Access.internal_inbox_ids(@account).include?(@conversation.inbox_id)
    return not_in_inbox unless in_inbox?

    not_yours unless @grant.conversations(@account.conversations.where(id: @conversation.id)).exists?
  end

  def internal
    finding('conversation.internal', 'warn', 'Es del chat interno', where: 'Chat interno',
                                                                    detail: 'No sale en la lista de conversaciones; solo la ven sus participantes.')
  end

  def in_inbox? = @grant.admin? || InboxMember.exists?(inbox_id: @conversation.inbox_id, user_id: @user.id)

  def not_in_inbox
    finding('conversation.not_in_inbox', 'fail', 'Existe, pero no estás en su bandeja',
            detail: 'Solo ves las conversaciones de las bandejas donde te agregaron.',
            action: "Pídele a un Administrador#{admins} que te agregue como colaborador de esa bandeja.",
            where: 'Configuración › Bandejas de Entrada › la bandeja › Colaboradores')
  end

  def not_yours
    detail = 'Tu rol solo te deja ver las conversaciones asignadas a ti'
    detail += @conversation.assignee_id ? ', y esa la tiene otra persona.' : '; esa no tiene a nadie asignado y tu rol no te deja tomarla.'
    finding('conversation.not_yours', 'fail', 'Existe, pero tu rol no te deja verla',
            detail: detail, action: "Pide que te la asignen o que un Administrador#{admins} cambie tu rol.")
  end

  def admins
    names = @account.administrators.where.not(id: @user.id).limit(3).pluck(:name).compact_blank
    names.any? ? " (#{names.join(', ')})" : ''
  end

  # Su lista recuerda el último estado que eligió; si nunca eligió, «Abiertas».
  def list_status = @user.ui_settings.to_h.dig('conversations_filter_by', 'status').presence || 'open'

  def status_finding
    shown = list_status
    return if shown == 'all' || shown == @conversation.status

    finding('conversation.other_status', 'warn', "Está en «#{STATUS[@conversation.status]}» y tu lista muestra «#{STATUS[shown]}»",
            action: "Cambia el estado de la lista a «#{STATUS[@conversation.status]}» o «Todas».", where: LIST)
  end

  # ConversationFinderCampaignTab: mientras la campaña la atiende, no sale en «No asignadas» ni en «Todas».
  def campaign_finding
    return unless in_campaign?

    sees = ConversationFinderCampaignTab::CAMPAIGN_ROLES.include?(@grant.role_key)
    finding('conversation.in_campaign', 'warn', 'La está atendiendo una campaña, por eso no sale en «Todas» ni en «No asignadas»',
            action: sees ? 'Búscala en la pestaña «En campaña».' : "#{ONLY_ADMINS}: pídeles que te la asignen.")
  end

  def in_campaign? = @conversation.assignee_id.nil? && @conversation.additional_attributes.to_h.key?('ai_campaign')

  def where_finding(out)
    tab = { @user.id => 'Mías', nil => 'No asignadas' }.fetch(@conversation.assignee_id, 'Todas')
    detail = "Bandeja «#{@conversation.inbox.name}», estado «#{STATUS[@conversation.status]}»#{", pestaña «#{tab}»" unless in_campaign?}."
    detail += ' No encontré nada que la esconda: puede estar más abajo, la lista va por la última actividad.' if out.empty?
    finding('conversation.visible', 'ok', "Sí la puedes ver: es la ##{@conversation.display_id}",
            detail: detail, action: 'Ábrela con el buscador o con su liga.')
  end

  # ---- un caso ----
  def ticket_findings(value)
    text = value.to_s.strip.delete_prefix('#')
    @target = "Por qué no aparece el caso #{text}"
    tickets = @account.case_tickets
    @ticket = tickets.find_by(folio: text.upcase) || (tickets.find_by(id: text) if text.match?(/\A\d+\z/))
    return [missing('ticket', "El caso #{text}")] unless @ticket
    return [hidden_ticket] unless @grant.case_tickets(tickets.where(id: @ticket.id)).exists?

    [visible_ticket, closed_ticket, scope_ticket].compact
  end

  def case_class = @ticket.case_type&.case_class || 'support'

  def hidden_ticket
    area = Access::Grant.area_for_case_class(case_class)
    detail = "Es de #{AREAS[area]} y tu rol no entra ahí."
    detail = 'Tu rol solo te deja ver los casos asignados a ti, y ese no lo es.' if @grant.allowed?(area)
    finding('ticket.role', 'fail', 'Existe, pero tu rol no te deja verlo',
            detail: detail, action: "Pide que te lo asignen o que un Administrador#{admins} cambie tu rol.")
  end

  def visible_ticket
    finding('ticket.visible', 'ok', 'Sí lo puedes ver',
            detail: "Está en «#{CLASSES[case_class]}», tipo «#{@ticket.case_type&.name || 'sin tipo'}».",
            action: 'Búscalo por su folio en esa sección de Tickets.')
  end

  def closed_ticket
    return unless CaseTicket::CLOSED_STATUSES.include?(@ticket.status)

    finding('ticket.closed', 'warn', 'Ya está cerrado y la lista empieza mostrando solo los pendientes',
            detail: 'El tablero también esconde los cerrados después de unos días.', action: 'Cambia el estado a «Cerrados» o «Todos».')
  end

  def scope_ticket
    return if @ticket.assignee_id == @user.id

    tab = @ticket.assignee_id ? 'Todos' : 'No asignados'
    finding('ticket.not_mine_tab', 'warn', 'No está asignado a ti y la lista empieza en «Míos»', action: "Cambia a la pestaña «#{tab}».")
  end
end
