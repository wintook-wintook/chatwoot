# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md), red general: qué cambió en la configuración hace poco. «Ayer servía y hoy
# no» casi siempre es un cambio. No es un diagnóstico: son pistas (estado unknown), nunca valores, solo qué se tocó y cuándo.
#   Support::Checks::Changes.new(account:, user:, grant:, zone:).call(days: 7) → [Support::Finding]
# De la bitácora de la cuenta (Audited::Audit, solo lo que hizo una persona: el sistema también guarda ahí) y de las versiones de
# los agentes IA. El Administrador ve todo y quién; los demás, solo lo de sus bandejas y su propio acceso, sin nombres.
class Support::Checks::Changes
  MAX = 6
  MAX_DAYS = 30
  TYPES = %w[Inbox InboxMember AccountUser AutomationRule Team TeamMember Webhook Macro].freeze
  NOISE = %w[message_templates message_templates_last_updated updated_at created_at id account_id].freeze
  OTHERS = { 'Team' => 'un equipo', 'TeamMember' => 'un equipo', 'Webhook' => 'un webhook', 'Macro' => 'una macro' }.freeze
  VERBS = { 'create' => 'Se creó', 'update' => 'Se cambió', 'destroy' => 'Se borró' }.freeze
  FIELDS = { 'name' => 'el nombre', 'working_hours_enabled' => 'el horario', 'enable_auto_assignment' => 'la asignación automática',
             'greeting_enabled' => 'el saludo', 'greeting_message' => 'el saludo', 'role' => 'el rol', 'availability' => 'su disponibilidad',
             'active' => 'si está prendida', 'conditions' => 'las condiciones', 'actions' => 'las acciones', 'event_name' => 'cuándo corre',
             'provider_config' => 'la conexión', 'timezone' => 'la zona horaria', 'url' => 'la dirección' }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(days: 7)
    @since = days.to_i.clamp(1, MAX_DAYS).days.ago
    (audits + versions).sort_by(&:first).reverse.map(&:last).uniq(&:title).first(MAX)
  end

  private

  def audits
    return [] unless defined?(Audited::Audit) && Audited::Audit.table_exists?

    rows = Audited::Audit.where(associated_type: 'Account', associated_id: @account.id, auditable_type: TYPES, created_at: @since..)
                         .where.not(user_id: nil).order(created_at: :desc).limit(200).to_a
    rows.select { |row| visible?(row) }.filter_map { |row| (text = describe(row)) && [row.created_at, finding(row, text)] }
  end

  def visible?(row)
    return true if @grant.admin?

    data = row.audited_changes.to_h
    case row.auditable_type
    when 'Inbox' then my_inboxes.include?(row.auditable_id)
    when 'InboxMember' then data['user_id'] == @user.id
    when 'AccountUser' then row.auditable_id == my_membership
    else false
    end
  end

  def my_inboxes = @my_inboxes ||= InboxMember.where(user_id: @user.id).pluck(:inbox_id)
  def my_membership = @my_membership ||= @account.account_users.where(user_id: @user.id).pick(:id)

  def describe(row)
    return member_text(row) if row.auditable_type == 'InboxMember'

    fields = row.audited_changes.to_h.keys - NOISE
    return if row.action == 'update' && (fields.empty? || fields == ['availability'])

    [VERBS.fetch(row.action, 'Se cambió'), subject(row), (changed(fields) if row.action == 'update')].compact.join(' ')
  end

  # Agregar o quitar a alguien de una bandeja: explica «ya no me llegan».
  def member_text(row)
    data = row.audited_changes.to_h
    inbox = @account.inboxes.find_by(id: data['inbox_id'])&.name || 'una bandeja borrada'
    verb = row.action == 'destroy' ? 'Se quitó de' : 'Se agregó a'
    who = data['user_id'] == @user.id ? 'a tu usuario' : "a #{User.find_by(id: data['user_id'])&.name || 'alguien'}"
    "#{verb} la bandeja «#{inbox}» #{who}"
  end

  def subject(row)
    case row.auditable_type
    when 'Inbox' then "la bandeja «#{name_of(@account.inboxes, row)}»"
    when 'AutomationRule' then "la automatización «#{name_of(@account.automation_rules, row)}»"
    when 'AccountUser' then "el acceso de #{row.auditable_id == my_membership ? 'tu usuario' : member_name(row)}"
    else OTHERS.fetch(row.auditable_type)
    end
  end

  def name_of(scope, row) = scope.find_by(id: row.auditable_id)&.name || row.audited_changes['name'] || 'borrada'
  def member_name(row) = @account.account_users.find_by(id: row.auditable_id)&.user&.name || 'alguien'

  def changed(fields)
    known = fields.sort.filter_map { |field| FIELDS[field] }.uniq
    known.any? ? "(#{known.first(3).join(', ')})" : '(sus ajustes)'
  end

  def finding(row, title)
    actor = @grant.admin? ? User.find_by(id: row.user_id)&.name : nil
    Support::Finding.new(code: "changes.#{row.auditable_type.underscore}", status: 'unknown', title: title,
                         detail: [("lo hizo #{actor}" if actor), at(row.created_at)].compact.join(', '))
  end

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  # Cada guardado de un agente: el 1.0 en tracking_template_versions; la ficha del 2.0, en motor2_versions (puede dejar uno en cada una).
  SAME_SAVE = 2.seconds
  def versions
    return [] unless @grant.allowed?('ai_agents')

    saves = [TrackingTemplateVersion, Motor2Version].flat_map do |table|
      table.where(account_id: @account.id, created_at: @since..).where.not(source: 'baseline').order(id: :desc).limit(50)
           .pluck(:tracking_template_id, :created_at)
    end
    saves.group_by(&:first).filter_map { |id, list| version_change(id, once(list.map(&:last))) }
  end

  def once(times) = times.sort.reverse.slice_when { |later, earlier| later - earlier > SAME_SAVE }.map(&:first)

  def version_change(id, times)
    name = @account.tracking_templates.find_by(id: id)&.name or return
    title = "Se guardaron cambios en el agente IA «#{name}»#{" (#{times.size} veces)" if times.many?}"
    [times.first, Support::Finding.new(code: 'changes.ai_agent', status: 'unknown', title: title, detail: "la última, el #{at(times.first)}")]
  end
end
