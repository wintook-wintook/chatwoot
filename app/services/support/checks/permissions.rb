# Agente de soporte · capa ② (docs/agente_soporte_plan.md F2): «no me deja», «no me aparece», «no veo…»
#   Support::Checks::Permissions.new(account:, user:, grant:).call(area: 'clients', action: 'delete', inbox_id: 4,
#                                                                 module_key: 'workshop', kinds: ['WhatsApp'])
# kinds: los canales que nombró sin decir la bandeja (nil si no habla de conversaciones). Antes de culpar al rol se ve si está en alguna.
# Explica en palabras su rol, el nivel de cada área (No entra · Solo lo suyo · Ve todo · Todo), lo que su rol no
# le deja hacer, en qué bandejas está, qué módulos están apagados y quién lo puede cambiar.
# Lo que pregunta (área, acción, bandeja, módulo) sale como problema si no lo tiene; el resumen sale como «ok»
# (informa, no es falla: un Vendedor con «Solo lo suyo» está bien configurado).
class Support::Checks::Permissions
  LABELS_PATH = Rails.root.join('app/javascript/dashboard/i18n/locale/es/agentMgmt.json')
  TEXTS_PATH = Rails.root.join('config/support/permissions.yml')

  def self.labels = @labels ||= JSON.parse(LABELS_PATH.read).fetch('ACCESS_ROLES').freeze
  def self.texts = @texts ||= YAML.safe_load_file(TEXTS_PATH).freeze

  def initialize(account:, user:, grant:)
    @account = account
    @user = user
    @grant = grant
  end

  def call(area: nil, action: nil, inbox_id: nil, module_key: nil, kinds: nil)
    kinds ||= [] if area.to_s == 'conversations'
    outside = outside_finding(kinds) if inbox_id.blank?
    asked = asked_findings(area_finding: area, action_finding: action, inbox_finding: inbox_id, module_finding: module_key)
    # Sin bandeja, su nivel en Conversaciones no es la causa.
    asked.reject! { |item| item.code == 'permission.conversations.own_only' } if outside
    Support::Report.new(check: 'permission', target: 'Tus permisos',
                        findings: [outside, role_finding, summary_finding, modules_finding, *asked].compact)
  end

  private

  def asked_findings(asked) = asked.filter_map { |check, value| send(check, value.to_s) if value.present? }

  def labels = self.class.labels
  def texts = self.class.texts

  def role_name = labels.dig('ROLES', @grant.role_key.upcase) || @grant.role_key
  def area_name(area) = labels.dig('AREAS', area.upcase) || area
  def level_name(level) = labels.dig('LEVELS', level.upcase) || level
  def action_name(action) = labels.dig('ACTIONS', action.upcase) || action

  def admins = @account.administrators.where.not(id: @user.id).limit(5).map { |admin| admin.name.presence || admin.email }

  def ask_admin
    names = admins
    names.any? ? "#{texts['ask_admin']} (#{names.join(', ')})" : texts['ask_admin']
  end

  def role_finding
    if @grant.admin?
      return Support::Finding.new(code: 'permission.role.administrator', status: 'ok', title: 'Eres Administrador',
                                  detail: labels['ADMIN_NOTE'])
    end

    Support::Finding.new(code: "permission.role.#{@grant.role_key}", status: 'ok', title: "Tu rol es «#{role_name}»",
                         detail: labels.dig('ROLE_HINTS', @grant.role_key.upcase), where: texts.dig('where', 'role'))
  end

  # Todas sus áreas y lo que su rol no le deja hacer, en una línea cada cosa.
  def summary_finding
    return if @grant.admin?

    areas = AccessRole::AREAS.map { |area| "#{area_name(area)}: #{level_name(@grant.level(area))}" }
    denied = AccessRole::ACTIONS.reject { |action| @grant.can?(action) }.map { |action| action_name(action) }
    detail = "#{areas.join(' · ')}."
    detail += " Tu rol no te deja: #{denied.join(' · ')}." if denied.any?
    Support::Finding.new(code: 'permission.summary', status: 'ok', title: 'Lo que tu rol te deja ver y hacer', detail: detail)
  end

  def area_finding(area)
    raise ArgumentError, "Área desconocida: #{area}" unless AccessRole::AREAS.include?(area)

    level = @grant.level(area)
    case level
    when 'none' then problem("permission.#{area}.no_access", "No tienes acceso a #{area_name(area)}",
                             format(texts['no_access'], area: area_name(area)))
    when 'view' then problem("permission.#{area}.read_only", "En #{area_name(area)} solo puedes ver",
                             format(texts['read_only'], area: area_name(area)))
    when 'own' then own_finding(area)
    else Support::Finding.new(code: "permission.#{area}.all", status: 'ok', title: "En #{area_name(area)} tienes «Todo»",
                              detail: 'Tu rol no te limita aquí: la causa es otra.')
    end
  end

  # «Solo lo suyo» no es falla, pero suele ser la causa de «no veo…»: aviso con qué ve y cómo pedir más.
  def own_finding(area)
    detail = texts.dig('own', area).to_s
    detail += ' Tampoco puedes tomar las que no tienen dueño.' if area == 'conversations' && !@grant.can?(:take_unassigned)
    Support::Finding.new(code: "permission.#{area}.own_only", status: 'warn', title: "En #{area_name(area)} ves solo lo tuyo",
                         detail: detail.strip, action: ask_admin, where: texts.dig('where', 'role'))
  end

  def action_finding(action)
    raise ArgumentError, "Acción desconocida: #{action}" unless AccessRole::ACTIONS.include?(action)

    if @grant.can?(action)
      return Support::Finding.new(code: "permission.action.#{action}", status: 'ok',
                                  title: "Tu rol sí te deja: #{action_name(action)}")
    end

    problem("permission.action.#{action}.denied", "Tu rol no te deja: #{action_name(action)}", nil)
  end

  def inbox_finding(inbox_id)
    inbox = @account.inboxes.find(inbox_id)
    member = @grant.admin? || inbox.inbox_members.exists?(user_id: @user.id)
    if member
      return Support::Finding.new(code: 'permission.inbox.member', status: 'ok', title: "Estás en la bandeja «#{inbox.name}»",
                                  detail: (texts.dig('own', 'conversations') if @grant.own?(:conversations)))
    end

    Support::Finding.new(code: 'permission.inbox.not_member', status: 'fail', title: "No estás en la bandeja «#{inbox.name}»",
                         detail: 'Por eso no ves sus conversaciones ni te llegan sus avisos.',
                         action: 'Pídele a un Administrador que te agregue como colaborador de esa bandeja.',
                         where: texts.dig('where', 'inbox'))
  end

  # Sin estar en la bandeja no ve nada de ella, diga lo que diga su rol. Nunca se le nombran las que no ve.
  def outside_finding(kinds)
    return if kinds.nil? || @grant.admin?

    missing = missing_kinds(kinds)
    return if my_inboxes.any? && missing.empty?

    of_kind = " de #{missing.to_sentence(locale: :es)}" if missing.any?
    Support::Finding.new(code: of_kind ? 'permission.inbox.none_of_kind' : 'permission.inbox.none', status: 'fail',
                         title: "No estás en ninguna bandeja#{of_kind}",
                         detail: 'Por eso no ves esas conversaciones ni te llegan sus avisos. No es por tu rol: no hace falta cambiarlo.',
                         action: 'Pídele a un Administrador que te agregue como colaborador de la bandeja que ven tus compañeros.',
                         where: texts.dig('where', 'inbox'))
  end

  def missing_kinds(kinds) = kinds.select { |kind| kind?(@account.inboxes, kind) && !kind?(my_inboxes, kind) }
  def my_inboxes = @my_inboxes ||= @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id)).to_a
  def kind?(inboxes, kind) = inboxes.any? { |inbox| Support::Checks::Channels.type_name(inbox).start_with?(kind) }

  def modules
    @modules ||= Kontrolya::Modules.new(@account)
  end

  def modules_finding
    off = Kontrolya::Modules::CATALOG.reject { |key, _mod| modules.open?(key) }.map { |_key, mod| mod['name'] }
    return if off.empty?

    Support::Finding.new(code: 'permission.modules.off', status: 'ok', title: 'Módulos apagados en tu empresa',
                         detail: "#{off.join(', ')}. Lo que es de esos módulos no aparece para nadie.", where: texts.dig('where', 'modules'))
  end

  def module_finding(key)
    mod = Kontrolya::Modules::CATALOG[key] || raise(ArgumentError, "Módulo desconocido: #{key}")
    return Support::Finding.new(code: "module.#{key}.on", status: 'ok', title: "El módulo «#{mod['name']}» está prendido") if modules.open?(key)

    action = @grant.admin? ? 'Préndelo tú: eres Administrador.' : 'Solo un Administrador lo puede prender.'
    Support::Finding.new(code: "module.#{key}.off", status: 'fail', title: "El módulo «#{mod['name']}» está apagado en tu empresa",
                         detail: 'Mientras esté apagado, lo de ese módulo no aparece para nadie.', action: action,
                         where: texts.dig('where', 'modules'))
  end

  def problem(code, title, detail)
    Support::Finding.new(code: code, status: 'fail', title: title, detail: detail, action: ask_admin, where: texts.dig('where', 'role'))
  end
end
