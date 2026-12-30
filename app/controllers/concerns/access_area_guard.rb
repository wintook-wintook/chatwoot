# Plan-Roles-Permisos — el candado por área en el servidor.
#
# Cada controlador de cuenta pertenece a un área del menú (AREA_BY_CONTROLLER).
# Si el rol del usuario no entra a esa área, la API contesta 403 aunque se
# llegue por URL; con nivel «view» solo se permite leer.
#
# Algunos controladores se leen desde otras pantallas (p. ej. la conversación
# carga los tableros o las plantillas), así que de esos solo se protege la
# escritura (WRITE_ONLY_AREAS): leer sigue abierto para no romper nada.
#
# Además expone `access_grant` y `account_case_tickets` (los casos que le tocan
# al usuario) para que los controladores no armen el alcance por su cuenta.
module AccessAreaGuard
  extend ActiveSupport::Concern

  # 'cases' = Ventas o Servicio (la clase de cada caso decide; ver Access::Grant).
  AREA_BY_CONTROLLER = {
    'conversations' => %w[conversations conversations/assignments conversations/labels conversations/messages
                          conversations/participants conversations/draft_messages conversations/direct_uploads
                          bulk_actions],
    'clients' => %w[contacts contacts/conversations contacts/contact_inboxes contacts/labels contacts/notes contacts/owners contacts/summaries
                    actions/contact_merges
                    organizations organization_addresses organization_crmzeus client_portal_links],
    'cases' => %w[case_tickets case_notes case_events case_activities case_conversations case_ticket_relations case_project_children
                  case_work_order_items case_tasks case_meetings case_meeting_series case_notices case_service_reports field_visits
                  case_task_client_entries case_faults],
    'agenda' => %w[case_tasks_index agenda_items quick_tasks agenda_visits],
    'campaigns' => %w[campaigns tracking_campaigns motor2_campaigns motor2_campaigns/files motor2_campaigns/offer_items
                      motor2_campaigns/contacts_csvs events event_capture_links email_signatures]
    # Presupuesto de ventas ya no es solo de Ventas (2026-12-03): todos lo ven; el controlador da a cada quien lo suyo
    # (SalesBudgetsController#own_only?) y solo Ventas en «Todo» captura.
  }.transform_values { |names| names.map { |name| "api/v1/accounts/#{name}" } }.freeze

  WRITE_ONLY_AREAS = {
    'sales' => %w[conversations/kanban],
    'ai_agents' => %w[tracking_templates knowledge_base],
    'settings' => %w[case_types case_type_columns case_type_fields case_type_column_tasks case_categories case_services
                     case_sla_policies case_portals case_settings case_folio_configs case_outcome_reasons task_outcomes case_rules
                     case_ai_configs kanban_processes kanban_type_processes access_roles]
  }.transform_values { |names| names.map { |name| "api/v1/accounts/#{name}" } }.freeze

  # POST que no cambian la conversación para nadie más: buscar, filtrar y marcar como leída/no leída (lo de cada
  # usuario). Con Conversaciones en «Ve todo (sin cambiar)» se tienen que poder usar.
  READ_ONLY_POSTS = {
    'api/v1/accounts/conversations' => %w[filter search_by_contacts update_last_seen unread]
  }.freeze

  included do
    before_action :enforce_access_area
  end

  private

  def access_grant
    @access_grant ||= Access::Grant.for(Current.account_user)
  end

  def account_case_tickets
    access_grant.case_tickets(Current.account.case_tickets)
  end

  def enforce_access_area
    return if access_grant.admin? || report_metrics_request?

    area, strict = controller_area
    render_access_denied if area && !area_permits_request?(area, strict)
  end

  # Estricta: hay que tener el área. Siempre: para escribir hay que poder escribir.
  def area_permits_request?(area, strict)
    return false if strict && !area_allowed?(area)

    request.get? || area_writable?(area) || read_only_post? || internal_conversation_request?(area)
  end

  def read_only_post?
    READ_ONLY_POSTS.fetch(controller_path, []).include?(action_name)
  end

  # feat/chat_interno: «Interno» no es de clientes; ahí manda InternalChannel::Access (sus participantes), no el
  # nivel de Conversaciones: quien solo ve conversaciones de clientes sí escribe en sus chats internos.
  def internal_conversation_request?(area)
    return false unless area == 'conversations' && controller_path.start_with?('api/v1/accounts/conversations')

    display_id = controller_path == 'api/v1/accounts/conversations' ? params[:id] : params[:conversation_id]
    return false if display_id.blank?

    Current.account.conversations.exists?(display_id: display_id,
                                          inbox_id: InternalChannel::Access.internal_inbox_ids(Current.account))
  end

  # [área, estricta?] del controlador actual; nil si no pertenece a ninguna.
  def controller_area
    strict = AREA_BY_CONTROLLER.find { |_, paths| paths.include?(controller_path) }&.first
    return [strict, true] if strict

    [WRITE_ONLY_AREAS.find { |_, paths| paths.include?(controller_path) }&.first, false]
  end

  def area_allowed?(area)
    area == 'cases' ? access_grant.case_area_allowed? : access_grant.allowed?(area)
  end

  def area_writable?(area)
    return access_grant.writable?(area) unless area == 'cases'

    access_grant.writable?(:sales) || access_grant.writable?(:service)
  end

  # El Dashboard de servicio sale de case_tickets#metrics; también es de Informes.
  def report_metrics_request?
    controller_path == 'api/v1/accounts/case_tickets' && action_name == 'metrics' && access_grant.allowed?(:reports)
  end

  # Casos para dashboards: quien ve todos los Informes ve la cuenta completa.
  def report_case_tickets
    return Current.account.case_tickets if %w[all view].include?(access_grant.level(:reports))

    account_case_tickets
  end

  def render_access_denied
    render json: { error: I18n.t('access_roles.denied') }, status: :forbidden
  end
end
