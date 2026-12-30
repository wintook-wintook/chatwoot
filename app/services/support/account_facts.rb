# Mejoras del agente de soporte · F3 (docs/mejoras_agente_soporte_plan.md): cómo está configurado algo de la cuenta, sin
# buscar fallas (eso es de Support::Checks): «¿qué horario tiene mi canal?», «¿quién atiende la #407?», «¿cuándo empieza
# mi campaña?», «dame la lista de usuarios».
#   Support::AccountFacts.new(account:, user:, grant:, zone:).call(topic, name: nil)
#     usuarios      nombre y rol (D2: solo el Administrador; a los demás, quiénes son sus administradores)
#     bandeja       con nombre: sus ajustes; sin nombre: la lista
#     conversacion  por número: estado, asignado, equipo, etiquetas, fechas
#     campana       con nombre o id: sus ajustes; sin nombre: la lista
#     agente_ia     con nombre: sus ajustes; sin nombre: la lista
#     equipos · etiquetas
# Solo lectura y con los permisos de quien pregunta. Nunca trae llaves, tokens, instrucciones del agente, mensajes ni
# el nombre del cliente (D7 del agente de soporte). Lo que no puede ver sale como ArgumentError con el motivo.
class Support::AccountFacts
  TOPICS = %w[usuarios bandeja conversacion campana agente_ia equipos etiquetas].freeze
  MAX_LISTED = 60
  CAMPAIGN_STATUS = { 'saved' => 'guardada, sin ponerse en curso', 'draft' => 'programada', 'running' => 'en curso',
                      'paused' => 'en pausa', 'finished' => 'terminada' }.freeze
  CONVERSATION_STATUS = { 'open' => 'abierta', 'resolved' => 'resuelta', 'pending' => 'pendiente', 'snoozed' => 'pospuesta' }.freeze
  PRIORITY = { 'low' => 'baja', 'medium' => 'media', 'high' => 'alta', 'urgent' => 'urgente' }.freeze
  DAYS = %w[domingo lunes martes miércoles jueves viernes sábado].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(topic, name: nil)
    raise ArgumentError, "tema: #{TOPICS.join(', ')}." unless TOPICS.include?(topic.to_s)

    send("#{topic}_facts", name.to_s.strip.delete_prefix('#').presence)
  end

  private

  def at(time) = time&.in_time_zone(@zone)&.strftime('%d/%m/%Y %H:%M')
  def yes_no(value) = value ? 'sí' : 'no'

  def listed(scope, &)
    { total: scope.count, lista: scope.limit(MAX_LISTED).map(&) }
  end

  # Por id, por nombre exacto o por parte del nombre. Con varias parecidas no se adivina: se devuelven para preguntar.
  def find_one(scope, value, what)
    by_id = value.match?(/\A\d+\z/) && scope.find_by(id: value)
    return by_id if by_id

    column = "#{scope.klass.table_name}.name"
    exact = scope.where("LOWER(#{column}) = ?", value.downcase).to_a
    return exact.first if exact.one?

    found = scope.where("#{column} ILIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(value)}%").limit(10).to_a
    return found.first if found.one?
    raise ArgumentError, "No encontré #{what} «#{value}» entre lo que puede ver." if found.empty?

    raise ArgumentError, "Hay varias parecidas, pregúntale cuál: #{found.map { |record| "«#{record.name}» (#{record.id})" }.join(', ')}."
  end

  # ---- usuarios ----
  def usuarios_facts(name)
    members = @account.account_users.includes(:user, :access_role).joins(:user).order('users.name')
    unless @grant.admin?
      admins = members.administrator.limit(MAX_LISTED).map { |member| member.user.name }
      return { nota: 'La lista de usuarios solo la ve el Administrador. Dile quiénes son sus administradores.', administradores: admins }
    end

    members = members.where('users.name ILIKE :q OR users.email ILIKE :q', q: "%#{ActiveRecord::Base.sanitize_sql_like(name)}%") if name
    listed(members) { |member| { nombre: member.user.name, rol: role_name(member) } }.merge(donde: 'Ajustes › Agentes')
  end

  def role_name(member)
    Support::Checks::Permissions.new(account: @account, user: member.user, grant: Access::Grant.for(member)).send(:role_name)
  end

  # ---- bandejas ----
  def inboxes
    scope = @account.inboxes.order(:name)
    @grant.admin? ? scope : scope.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  def channels = @channels ||= Support::Checks::Channels.new(account: @account, user: @user, grant: @grant, zone: @zone)
  def channel_name(inbox) = channels.send(:type_name, inbox)

  def bandeja_facts(name)
    return listed(inboxes.includes(:channel)) { |inbox| { nombre: inbox.name, canal: channel_name(inbox) } } unless name

    inbox_detail(find_one(inboxes, name, 'la bandeja'))
  end

  # -- fichas: una línea por dato, sin lógica
  def inbox_detail(inbox)
    channel = inbox.channel
    { nombre: inbox.name, canal: channel_name(inbox), proveedor: channel.try(:provider).presence,
      numero: channel.try(:phone_number).presence, correo: channel.try(:email).presence, sitio: channel.try(:website_url).presence,
      asignacion_automatica: yes_no(inbox.enable_auto_assignment), encuesta_de_satisfaccion: yes_no(inbox.csat_survey_enabled),
      saludo: (inbox.greeting_message.to_s.truncate(200) if inbox.greeting_enabled), horario: schedule(inbox),
      colaboradores: inbox_members(inbox), agentes_ia: attending(inbox),
      donde: ("Ajustes › Bandejas de Entrada › «#{inbox.name}»" if @grant.admin?) }.compact
  end

  def schedule(inbox)
    return 'sin horario: atiende siempre' unless inbox.working_hours_enabled

    days = inbox.working_hours.sort_by(&:day_of_week).map { |day| "#{DAYS[day.day_of_week]}: #{hours(day)}" }
    "#{days.join(' · ')} (zona #{inbox.timezone})"
  end

  def hours(day)
    return 'cerrado' if day.closed_all_day
    return 'todo el día' if day.open_all_day

    format('%<oh>02d:%<om>02d a %<ch>02d:%<cm>02d', oh: day.open_hour, om: day.open_minutes, ch: day.close_hour, cm: day.close_minutes)
  end

  # D2: los nombres solo al Administrador.
  def inbox_members(inbox)
    names = inbox.members.order(:name).pluck(:name)
    @grant.admin? ? { total: names.size, nombres: names.first(MAX_LISTED) } : { total: names.size }
  end

  def attending(inbox)
    Support::AiAttendance.new(@account).agents_for(inbox).uniq { |template, _how| template.id }
                         .map { |template, how| "«#{template.name}» (#{how})" }.presence || 'ninguno'
  end

  # ---- una conversación ----
  def conversacion_facts(number)
    raise ArgumentError, 'Falta el número de la conversación (#123): pídeselo.' unless number&.match?(/\A\d+\z/)

    visible = @grant.conversations(@account.conversations).where(inbox_id: inboxes.reorder(nil).select(:id))
    conversation_detail(visible.find_by(display_id: number) ||
                        raise(ArgumentError, "No encontré la conversación ##{number} o no la tiene a la vista."))
  end

  # -- fichas: una línea por dato, sin lógica
  def conversation_detail(conversation)
    { numero: conversation.display_id, estado: CONVERSATION_STATUS[conversation.status], bandeja: conversation.inbox.name,
      asignada_a: conversation.assignee&.name || 'nadie', equipo: conversation.team&.name || 'ninguno',
      prioridad: PRIORITY[conversation.priority] || 'sin prioridad', etiquetas: conversation.label_list.to_a,
      creada: at(conversation.created_at), ultima_actividad: at(conversation.last_activity_at) }
  end

  # ---- campañas ----
  def campana_facts(name)
    raise ArgumentError, 'Su rol no entra a Campañas: que lo pida al Administrador.' unless @grant.allowed?('campaigns')

    scope = @account.tracking_campaigns.real.order(updated_at: :desc)
    return listed(scope) { |campaign| { id: campaign.id, nombre: campaign.name, estado: CAMPAIGN_STATUS[campaign.status] } } unless name

    campaign_detail(find_one(scope, name, 'la campaña'))
  end

  # rubocop:disable Metrics/AbcSize -- fichas: una línea por dato, sin lógica
  def campaign_detail(campaign)
    { id: campaign.id, nombre: campaign.name, estado: CAMPAIGN_STATUS[campaign.status], motivo_de_pausa: campaign.paused_reason.presence,
      tipo: campaign.continuous? ? 'continua (la alimentan las automatizaciones)' : 'por lote',
      motor: campaign.engine, bandeja: campaign.inbox&.name || 'ninguna', agente_ia: campaign.tracking_template&.name,
      empieza: at(campaign.scheduled_for), termina: at(campaign.ends_at), tope_por_dia: campaign.daily_cap,
      respeta_horario: yes_no(campaign.respect_working_hours), asunto: campaign.email_subject.presence,
      inscritos: campaign.entries.where(status: 'enrolled').count, omitidos: campaign.entries.where(status: 'skipped').count,
      la_creo: campaign.user&.name }.compact
  end
  # rubocop:enable Metrics/AbcSize

  # ---- agentes IA ----
  def agente_ia_facts(name)
    raise ArgumentError, 'Su rol no entra a Agentes IA: que lo pida al Administrador.' unless @grant.allowed?('ai_agents')

    scope = @account.tracking_templates.listable.where(archived_at: nil).order(:name)
    return agents_list(scope) unless name

    agent = find_one(scope, name, 'el agente IA')
    agent_detail(agent).merge(Support::AgentsAtWork.new(@account, scope.where(id: agent.id), inboxes: inboxes).of(agent))
  end

  # Existir no es estar trabajando: van los dos totales y, primero, los que trabajan.
  def agents_list(scope)
    work = Support::AgentsAtWork.new(@account, scope, inboxes: inboxes)
    ids = scope.pluck(:id).partition { |id| work.ids.include?(id) }.flatten
    listed(scope.reorder(nil).in_order_of(:id, ids)) { |agent| { id: agent.id, nombre: agent.name, motor: agent.engine }.merge(work.of(agent)) }
      .merge(trabajando: work.ids.size, donde: 'Agentes IA › Agentes',
             nota: '«total» son los que existen; en ejecución, activos o trabajando son solo los de «trabajando» (trabaja: sí).')
  end

  # rubocop:disable Metrics/AbcSize -- fichas: una línea por dato, sin lógica
  # Las bandejas se nombran solo si la persona las ve.
  def agent_detail(agent)
    visible = inboxes.where(id: [agent.inbox_id, *agent.attend_inbox_ids].compact)
    { id: agent.id, nombre: agent.name, nombre_ante_el_cliente: agent.customer_display_name.presence, motor: agent.engine,
      objetivo: agent.objective.to_s.truncate(300), atiende_bandejas_solo: (yes_no(agent.attending) if Motor2.on?(agent)),
      bandejas: visible.pluck(:name), en_pruebas: yes_no(agent.testing), zona_horaria: agent.timezone.presence,
      reintento_cada: "#{agent.retry_interval_value} #{{ 'days' => 'días', 'hours' => 'horas', 'minutes' => 'minutos' }
                      .fetch(agent.retry_interval_unit.to_s, agent.retry_interval_unit)}",
      ultimo_cambio: at(agent.updated_at) }.compact
  end
  # rubocop:enable Metrics/AbcSize

  # ---- equipos y etiquetas ----
  def equipos_facts(_name)
    listed(@account.teams.order(:name)) { |team| { nombre: team.name, integrantes: team.members.count } }
  end

  def etiquetas_facts(_name) = listed(@account.labels.order(:title), &:title)
end
