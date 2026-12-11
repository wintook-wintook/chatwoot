# frozen_string_literal: true

# ================================================================================
# @tickets_cases
# ================================================================================
# Servicio: Cases::OrchestratorService
# Responsabilidad: Punto de entrada único para crear o encontrar un CaseTicket.
#
# Dos formas de crear un ticket:
#   - find_or_create_from_message  → automático, desde un mensaje entrante
#   - create_for_manual            → manual, desde el agente en el panel
#
# find_active_ticket → busca un ticket no cerrado/cancelado para el contacto
# ================================================================================

class Cases::OrchestratorService
  def initialize(account:, contact: nil, conversation: nil)
    @account      = account
    @contact      = contact
    @conversation = conversation
  end

  # Con `case_class`, solo un caso vigente de ESA clase: una venta abierta no
  # absorbe una solicitud de soporte ni al revés (mismo criterio que la
  # Automatización, ver find_active_ticket_for_automation).
  def find_active_ticket(case_class: nil)
    scope = CaseTicket.where(account: @account, contact: @contact).where.not(status: %w[closed cancelled])
    scope = scope.of_class(case_class) if case_class.present?
    scope.order(created_at: :desc).first
  end

  # La clase de un tipo de la cuenta (o la del tipo por defecto, si no se pide uno).
  def case_class_for(case_type_id)
    resolve_case_type(case_type_id)&.case_class || 'support'
  end

  def find_or_create_from_message(message, tracking: nil)
    ticket = find_active_ticket(case_class: default_case_type&.case_class)
    return ticket if ticket

    ticket = CaseTicket.create!(
      account: @account,
      contact: @contact,
      conversation: @conversation,
      contact_tracking: tracking,
      case_type: default_case_type,
      origin: infer_origin(message),
      priority: :medium,
      assignee_type: :bot,
      title: title_from_message(message)
    )
    enqueue_ai_classification(ticket) # @tickets_cases 3B
    ticket
  end

  def create_for_manual(title:, priority: nil, case_type_id: nil, description: nil,
                        ticket_kind: nil, impact: nil, urgency: nil,
                        affected_service_id: nil, category_id: nil, custom_attributes: {},
                        assignee_id: nil, team_id: nil, commercial: {}, work_order: {}, project: {}, organization: nil)
    # @tickets_cases — asignación manual al crear (opcional). Resueltos dentro de
    # la cuenta. Si el agente asignó a mano, gana sobre las reglas (skip_assignment).
    assignee = @account.users.find_by(id: assignee_id) if assignee_id.present?
    team     = @account.teams.find_by(id: team_id)     if team_id.present?

    attrs = {
      account: @account,
      contact: @contact,
      organization: organization, # 2026-12-07 — sin contacto, el caso es de la organización (con contacto, la suya)
      conversation: @conversation,
      case_type: resolve_case_type(case_type_id),
      origin: :manual,
      assignee: assignee,
      team: team,
      assignee_type: if assignee
                       :agent
                     else
                       (team ? :team : :bot)
                     end,
      title: title,
      description: description,
      # @tickets_cases 2K — valores de los campos personalizados del tipo de caso.
      custom_attributes: custom_attributes || {}
    }
    # priority: si viene vacío y hay impacto+urgencia, lo deriva la matriz ITIL;
    # si no, aplica el default del modelo (medium).
    attrs[:priority]    = priority    if priority.present?
    attrs[:ticket_kind] = ticket_kind if ticket_kind.present?
    attrs[:impact]      = impact      if impact.present?
    attrs[:urgency]     = urgency     if urgency.present?
    # Resueltos dentro del scope de la cuenta (evita vincular registros de otra cuenta).
    attrs[:affected_service_id] = @account.case_services.where(id: affected_service_id).pick(:id) if affected_service_id.present?
    attrs[:category_id]         = @account.case_categories.where(id: category_id).pick(:id) if category_id.present?
    # Plan-Clase-Comercial F3 — monto, moneda, cierre estimado y probabilidad de una oportunidad.
    attrs.merge!(commercial.to_h.stringify_keys.slice(*CaseTicket::COMMERCIAL_FIELDS).compact_blank.symbolize_keys)
    attrs.merge!(work_order_attrs(work_order)) # Plan-Clase-Orden-de-Trabajo F2a
    attrs.merge!(project_attrs(project)) # Plan-Clase-Proyecto P1

    ticket = CaseTicket.create!(attrs)
    # Asignación manual presente → las reglas no reasignan (sí enriquecen lo demás).
    Cases::RuleEngineService.new(ticket, skip_assignment: assignee.present? || team.present?).evaluate!
    enqueue_ai_classification(ticket) # @tickets_cases 3B
    ticket
  end

  # @tickets_cases — punto de entrada para la Automatización nativa de Chatwoot
  # (dispara sobre una Conversation, sin un mensaje puntual garantizado — a
  # diferencia de find_or_create_from_message). Criterio anti-duplicado PROPIO
  # de este flujo (por contacto, igual que find_active_ticket, pero excluyendo
  # todo CaseTicket::CLOSED_STATUSES en vez de solo closed/cancelled): un caso
  # resuelto o en validación tampoco cuenta como vigente acá, para que volver a
  # ejecutar la automatización sobre un caso ya resuelto abra uno nuevo en vez
  # de tocar el viejo sin reabrirlo. Los otros 3 flujos que usan
  # find_active_ticket (mensajes entrantes, directiva IA, seguimientos)
  # siguen con el criterio angosto de siempre — no se tocan acá.
  #   - título/descripción/clasificación: intake IA sobre la conversación si
  #     la cuenta la tiene activa; si no, el mismo fallback de siempre (último
  #     mensaje entrante truncado).
  #   - tipo de caso: el que fije la regla (case_type_id) SIEMPRE gana sobre
  #     lo que sugiera la IA — es una elección explícita del admin.
  #   - servicio/categoría/prioridad: los sugiere la IA si está disponible; si
  #     no, quedan sin fijar para que el agente los complete después (la
  #     prioridad cae al default del modelo o a la matriz ITIL si hay impacto/
  #     urgencia).
  #   - asignación: SIEMPRE vía Cases::RuleEngineService, nunca hardcodeada
  #     acá, igual que el resto de las vías de alta.
  def create_from_automation(case_type_id: nil)
    ticket = find_active_ticket_for_automation(case_type_id)
    if ticket
      ticket.update!(conversation: @conversation) if ticket.conversation_id.nil? && @conversation.present?
      return ticket
    end

    ticket = CaseTicket.create!(automation_ticket_attrs(case_type_id))
    Cases::RuleEngineService.new(ticket).evaluate!
    enqueue_ai_classification(ticket)
    ticket
  end

  # @tickets_cases — User Portal (P1): ticket abierto por el cliente desde el portal.
  # origin: web. La asignación la deciden las reglas (rutea por tipo). El folio se
  # genera en before_create del modelo. La conversación ya viene resuelta por el caller.
  def create_from_portal(title:, case_type_id: nil, description: nil, priority: nil, custom_attributes: {})
    attrs = {
      account: @account,
      contact: @contact,
      conversation: @conversation,
      case_type: resolve_case_type(case_type_id),
      origin: :web,
      assignee_type: :bot,
      title: title,
      description: description,
      custom_attributes: custom_attributes || {}
    }
    attrs[:priority] = priority if priority.present?

    ticket = CaseTicket.create!(attrs)
    Cases::RuleEngineService.new(ticket).evaluate!
    enqueue_ai_classification(ticket) # @tickets_cases 3B
    ticket
  end

  # @tickets_cases Fase C — ticket interno (agente→agente, sin contacto).
  # requester = agente solicitante; assignee = agente que lo atenderá (opcional).
  # No encola clasificación IA (no hay mensaje de cliente que clasificar).
  def create_internal(requester:, title:, assignee: nil, team: nil, priority: nil, case_type_id: nil,
                      description: nil, ticket_kind: nil, impact: nil, urgency: nil,
                      affected_service_id: nil, category_id: nil, custom_attributes: {}, work_order: {},
                      project: {})
    attrs = {
      account: @account,
      contact: nil,
      requester: requester,
      case_type: resolve_case_type(case_type_id),
      origin: :internal,
      assignee: assignee,
      team: team,
      assignee_type: if assignee
                       :agent
                     else
                       (team ? :team : :bot)
                     end,
      title: title,
      description: description,
      custom_attributes: custom_attributes || {}
    }
    # priority: si viene vacío y hay impacto+urgencia, lo deriva la matriz ITIL;
    # si no, aplica el default del modelo (medium).
    attrs[:priority]    = priority    if priority.present?
    attrs[:ticket_kind] = ticket_kind if ticket_kind.present?
    attrs[:impact]      = impact      if impact.present?
    attrs[:urgency]     = urgency     if urgency.present?
    # Resueltos dentro del scope de la cuenta (evita vincular registros de otra cuenta).
    attrs[:affected_service_id] = @account.case_services.where(id: affected_service_id).pick(:id) if affected_service_id.present?
    attrs[:category_id]         = @account.case_categories.where(id: category_id).pick(:id) if category_id.present?
    attrs.merge!(work_order_attrs(work_order)) # Plan-Clase-Orden-de-Trabajo F2a — orden sin cliente
    attrs.merge!(project_attrs(project)) # Plan-Clase-Proyecto P1 — proyecto interno

    ticket = CaseTicket.create!(attrs)
    # Asignación manual presente (agente/equipo) → las reglas no reasignan.
    Cases::RuleEngineService.new(ticket, skip_assignment: assignee.present? || team.present?).evaluate!
    ticket
  end

  # @tickets_cases — alta desde el intake IA (directiva @crear_ticket inteligente).
  # El ticket llega YA poblado (título/descripción/clasificación) por Cases::Ai::Intake,
  # así que NO se encola la clasificación async (evita una llamada extra y no pisa
  # lo que el intake ya decidió). `force_priority` hace que la prioridad dada gane
  # sobre la matriz ITIL (directiva o ajuste por riesgo). El ruteo por reglas lo
  # dispara el caller (TicketCreatorService), igual que en el flujo automático.
  def create_from_ai(message:, title:, tracking: nil, description: nil, priority: nil,
                     case_type_id: nil, ticket_kind: nil, impact: nil, urgency: nil,
                     affected_service_id: nil, category_id: nil,
                     custom_attributes: {}, force_priority: false)
    attrs = {
      account: @account,
      contact: @contact,
      conversation: @conversation,
      contact_tracking: tracking,
      case_type: resolve_case_type(case_type_id),
      origin: infer_origin(message),
      assignee_type: :bot,
      title: title.to_s.strip.presence || title_from_message(message),
      description: description,
      custom_attributes: custom_attributes || {}
    }
    attrs[:priority]    = priority    if priority.present?
    attrs[:ticket_kind] = ticket_kind if ticket_kind.present?
    attrs[:impact]      = impact      if impact.present?
    attrs[:urgency]     = urgency     if urgency.present?
    attrs[:affected_service_id] = @account.case_services.where(id: affected_service_id).pick(:id) if affected_service_id.present?
    attrs[:category_id]         = @account.case_categories.where(id: category_id).pick(:id) if category_id.present?

    ticket = CaseTicket.new(attrs)
    ticket.skip_priority_derivation = true if force_priority && priority.present?
    ticket.save!
    ticket
  end

  private

  # Plan-Clase-Orden-de-Trabajo F2a — dirección, horas y facturable de una orden
  # (vacíos se omiten; `billable` sí cuenta en false).
  # Plan-Clase-Proyecto P1 — fechas, presupuesto y avance de un proyecto (vacíos se omiten).
  def project_attrs(project)
    project.to_h.stringify_keys.slice(*CaseTicket::PROJECT_FIELDS).compact_blank.symbolize_keys
  end

  def work_order_attrs(work_order)
    data = work_order.to_h.stringify_keys.slice(*CaseTicket::WORK_ORDER_FIELDS)
    data.reject { |key, value| key != 'billable' && value.blank? }.symbolize_keys
  end

  # @tickets_cases — versión de find_active_ticket solo para create_from_automation:
  # excluye CaseTicket::CLOSED_STATUSES completo (resolved, validating, closed,
  # cancelled) en vez de únicamente closed/cancelled. No se usa el nombre
  # find_active_ticket para no ampliar sin querer el criterio de los otros 3
  # flujos que sí llaman a ese método.
  # Plan-Clase-Comercial F3 (hallazgo #4): con un tipo pedido, solo se reutiliza un
  # caso vigente de la MISMA clase; una venta no absorbe un ticket de soporte ni al revés.
  def find_active_ticket_for_automation(case_type_id = nil)
    scope = CaseTicket.where(account: @account, contact: @contact).where.not(status: CaseTicket::CLOSED_STATUSES)
    type = @account.case_types.find_by(id: case_type_id) if case_type_id.present?
    scope = scope.of_class(type.case_class) if type
    scope.order(created_at: :desc).first
  end

  # @tickets_cases 3B — encola la clasificación IA si la cuenta la tiene activa
  # (off/suggest/auto). El job se autoprotege; corre en background sin bloquear.
  def enqueue_ai_classification(ticket)
    return unless CaseAiConfig.for_account(@account).active?(:classify)

    Cases::Ai::ClassifyJob.perform_later(ticket.id)
  rescue StandardError => e
    Rails.logger.error("[GestorTickets] enqueue ai classify: #{e.message}")
  end

  # Tipo de caso por defecto de la cuenta: el primero por posición DE SOPORTE (un
  # alta sin tipo —mensaje entrante, IA no disponible— nunca debe volverse una
  # oportunidad, una orden o un proyecto solo porque ese tipo quedó primero en la
  # lista). Garantiza que la cuenta tenga sus tipos por defecto creados.
  def default_case_type
    types = CaseType.ensure_defaults_for(@account).active.to_a
    types.find { |t| (t.case_class.presence || 'support') == 'support' } || types.first
  end

  def resolve_case_type(case_type_id)
    return default_case_type if case_type_id.blank?

    @account.case_types.active.find_by(id: case_type_id) || default_case_type
  end

  def infer_origin(message)
    case message.inbox&.channel_type
    when 'Channel::Whatsapp'  then :whatsapp
    when 'Channel::WebWidget' then :web
    when 'Channel::Email'     then :email
    else :bot
    end
  end

  def title_from_message(message)
    message.content.to_s.strip.truncate(100).presence || 'Consulta sin título'
  end

  # Atributos del ticket creado desde Automatización: título/descripción/
  # clasificación de la IA si está disponible, con el fallback de siempre si no.
  # Los campos con enum/FK NOT NULL (ticket_kind, impact, urgency, servicio,
  # categoría) solo se incluyen si la IA los sugirió — pasar `nil` explícito
  # pisaría el default de la columna y rompería la inserción; sin IA, quedan
  # sin fijar para que el agente los complete después.
  def automation_ticket_attrs(case_type_id)
    message = representative_message
    fields  = ai_intake_fields
    title   = fields&.dig('title').presence || (message ? title_from_message(message) : 'Caso generado por automatización')
    origin  = message ? infer_origin(message) : :bot

    attrs = {
      account: @account,
      contact: @contact,
      conversation: @conversation,
      case_type: resolve_case_type(case_type_id || fields&.dig('case_type_id')),
      origin: origin,
      assignee_type: :bot,
      title: title,
      description: fields&.dig('description')
    }
    return attrs if fields.blank?

    attrs[:ticket_kind] = fields['ticket_kind'] if fields['ticket_kind'].present?
    attrs[:impact]      = fields['impact']      if fields['impact'].present?
    attrs[:urgency]     = fields['urgency']     if fields['urgency'].present?
    attrs[:affected_service_id] = @account.case_services.where(id: fields['affected_service_id']).pick(:id) if fields['affected_service_id'].present?
    attrs[:category_id]         = @account.case_categories.where(id: fields['category_id']).pick(:id) if fields['category_id'].present?
    attrs
  end

  # @tickets_cases — mensaje de referencia para inferir origen/título cuando no
  # hay un mensaje puntual disparando la creación (eventos de Automatización
  # sobre la conversación). El entrante más reciente.
  def representative_message
    return nil if @conversation.blank?

    @conversation.messages.where(message_type: 0).reorder(created_at: :desc).first
  end

  # Intake IA sobre la conversación completa, o nil si la cuenta no tiene IA de
  # clasificación activa o el LLM falla (el caller degrada al alta básica).
  def ai_intake_fields
    return nil if @conversation.blank?
    return nil unless CaseAiConfig.for_account(@account).active?(:classify)

    intake = Cases::Ai::Intake.new(account: @account)
    return nil unless intake.available?

    intake.extract(conversation_text: conversation_text_for_intake)
  rescue StandardError => e
    Rails.logger.error("[GestorTickets] automation ai intake: #{e.message}")
    nil
  end

  # Transcripción reciente (Cliente/Bot) para darle contexto al intake.
  def conversation_text_for_intake
    msgs = @conversation.messages.where(message_type: [0, 1]).reorder(created_at: :desc).limit(8).reverse
    msgs.map { |m| "#{m.incoming? ? 'Cliente' : 'Bot'}: #{m.content.to_s.strip.truncate(200)}" }.join("\n")
  end
end
