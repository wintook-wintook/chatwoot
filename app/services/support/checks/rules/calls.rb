# Agente de soporte · F18 (docs/agente_soporte_plan.md §10.1), reglas de llamadas de WhatsApp: «no me entra la llamada».
# Lo que decide Whatsapp::IncomingCallService y a quién le suena (Calls::Broadcaster), por bandeja de WhatsApp:
# solo la API oficial; la cuenta con llamadas; activadas en la bandeja; que acepte entrantes; el aviso `calls` de Meta
# (manual: hay que marcarlo en la App de Meta); a quién suena (y si a ti); y cómo terminaron las de los últimos 7 días.
#   Support::Checks::Rules::Calls.new(account:, user:, grant:, zone:).call(inbox: 'Ventas' | 42 | nil)
class Support::Checks::Rules::Calls
  RECENT = 7.days
  STRATEGY = { 'cascade' => 'al asignado si está en línea; si no, a los en línea de la bandeja; si no hay nadie, a todos',
               'all_online' => 'a todos los en línea de la bandeja' }.freeze
  ENDED = { 'no_answer' => 'nadie contestó', 'failed' => 'fallaron', 'rejected' => 'se rechazaron' }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(inbox: nil)
    inboxes = whatsapp_inboxes(inbox)
    raise ArgumentError, 'No tienes bandejas de WhatsApp.' if inboxes.empty?

    findings = feature_off ? [feature_off] : inboxes.flat_map { |item| inbox_findings(item) }
    Support::Report.new(check: 'module_rules', target: 'Llamadas de WhatsApp', findings: findings)
  end

  private

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def where_of(inbox) = "Ajustes › Bandejas › «#{inbox.name}» › Llamadas"

  def whatsapp_inboxes(value)
    scope = @account.inboxes.where(channel_type: 'Channel::Whatsapp').order(:id)
    return scope.to_a if value.blank?

    [scope.find_by(id: value.to_s[/\A\d+\z/]) || scope.find_by('inboxes.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%")]
      .compact.presence || raise(ArgumentError, "No encontré la bandeja de WhatsApp «#{value}».")
  end

  def feature_off
    return if @account.feature_enabled?('whatsapp_calls')

    @feature_off ||= finding('rules.calls.feature_off', 'warn', 'Tu cuenta no tiene llamadas de WhatsApp',
                             action: 'Pídeselas a Kontrolya (levanta un caso a soporte).')
  end

  def inbox_findings(inbox)
    channel = inbox.channel
    unless channel.voice_calling_supported?
      return [finding('rules.calls.not_cloud', 'warn', "«#{inbox.name}» no puede recibir llamadas",
                      detail: 'Las llamadas solo funcionan con la API oficial de WhatsApp (Cloud API).')]
    end
    return [off(inbox)] unless channel.voice_enabled?
    return [outbound_only(inbox)] unless channel.inbound_calls_allowed?

    [webhook_finding(inbox), ring_finding(inbox), *recent_findings(inbox)].compact
  end

  def off(inbox)
    finding('rules.calls.off', 'fail', "«#{inbox.name}» tiene las llamadas apagadas", where: where_of(inbox),
                                                                                      action: 'Actívalas en la pestaña Llamadas de la bandeja.')
  end

  def outbound_only(inbox)
    finding('rules.calls.outbound_only', 'fail', "«#{inbox.name}» solo hace llamadas, no las recibe",
            where: where_of(inbox), action: 'Cambia la dirección a «Entrantes y salientes».')
  end

  # Sin el aviso `calls` de Meta, la llamada nunca llega al sistema.
  def webhook_finding(inbox)
    return unless inbox.channel.provider_config['calls_webhook'] == 'manual'

    never = !Call.exists?(inbox_id: inbox.id, direction: :incoming)
    finding('rules.calls.manual_webhook', never ? 'fail' : 'warn', "«#{inbox.name}» necesita el aviso de llamadas marcado en Meta",
            detail: "La bandeja se configuró a mano: Meta solo avisa si en la App de Meta está marcado «calls»#{if never
                                                                                                                  '; nunca ha llegado una llamada'
                                                                                                                end}.",
            action: 'En la App de Meta › WhatsApp › Configuración › Webhooks, marca «calls».')
  end

  def ring_finding(inbox)
    strategy = inbox.channel.provider_config['ring_strategy'] == 'all_online' ? 'all_online' : 'cascade'
    member = inbox.assignable_agents.include?(@user)
    detail = "Suena #{STRATEGY[strategy]}. Solo suena con el sistema abierto en el navegador (o la app)."
    return finding('rules.calls.ring', 'ok', "En «#{inbox.name}» te suena a ti también", detail: detail) if member

    finding('rules.calls.not_member', 'warn', "En «#{inbox.name}» a ti no te suena: no estás en esa bandeja",
            detail: detail, where: "Ajustes › Bandejas › «#{inbox.name}» › Agentes")
  end

  def recent_findings(inbox)
    calls = Call.where(inbox_id: inbox.id, direction: :incoming, created_at: RECENT.ago..)
    missed = calls.where(status: ENDED.keys).group(:status).count
    return [] if calls.none?

    text = missed.map { |status, count| "#{count} #{ENDED[status]}" }.join(', ')
    status = missed.values.sum.positive? ? 'warn' : 'ok'
    [finding('rules.calls.recent', status, "«#{inbox.name}»: #{calls.count} llamadas entrantes en 7 días#{" (#{text})" if text.present?}",
             detail: "La última, el #{at(calls.maximum(:created_at))}.")]
  end

  def finding(code, status, title, **opts) = Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where))
end
