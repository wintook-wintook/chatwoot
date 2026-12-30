# Agente de soporte · capa ① canales (docs/agente_soporte_plan.md F3): «no recibo mensajes», «no envía», «no me llegan
# los correos», «¿qué canales tengo?».
#   Support::Checks::Channels.new(account:, user:, grant:, zone:).call             → todas sus bandejas, de un vistazo
#   Support::Checks::Channels.new(…).call(inbox_id: 4, days: 7, deep: true)        → una bandeja a fondo
# Solo las bandejas que la persona ve (Administrador: todas; los demás: donde es colaborador). De un vistazo no le
# pregunta nada a Meta; a fondo, en WhatsApp Cloud corre el Diagnóstico completo (Whatsapp::HealthCheckService) y
# en los demás Support::Checks::ChannelLive.
# Códigos: channel.<tipo>.<revisión> (channel.email.imap_auth, channel.whatsapp.token, channel.facebook_page.reauthorization_required…)
class Support::Checks::Channels
  TEXTS_PATH = Rails.root.join('config/support/channels.yml')
  DEFAULT_DAYS = 7
  # Sin mensajes entrantes en este tiempo se avisa (no en el chat del sitio, API ni interno: ahí el silencio es normal).
  QUIET_AFTER = 3.days
  QUIET_SKIP = %w[web_widget api internal].freeze
  # El buzón se lee cada minuto: sin una lectura buena en este tiempo, algo pasa.
  IMAP_STALE = 30.minutes

  def self.texts = @texts ||= YAML.safe_load_file(TEXTS_PATH).freeze

  # «WhatsApp», «Correo»… Twilio es el mismo tipo de canal para SMS y para WhatsApp: el nombre sale del medio.
  def self.type_name(inbox)
    type = inbox.channel_type.to_s.demodulize.underscore
    type = 'twilio_whatsapp' if type == 'twilio_sms' && inbox.channel.try(:whatsapp?)
    texts.dig('names', type) || type.humanize
  end

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(inbox_id: nil, days: DEFAULT_DAYS, deep: true)
    @days = days.to_i.clamp(1, 30)
    return overview if inbox_id.blank?

    inbox = inboxes.find_by(id: inbox_id) || raise(ArgumentError, 'Esa bandeja no existe o no estás en ella.')
    Support::Report.new(check: 'channel', target: inbox.name, findings: inbox_findings(inbox, deep: deep))
  end

  private

  def texts = self.class.texts

  def inboxes
    scope = @account.inboxes.order(:name)
    @grant.admin? ? scope : scope.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  # Todas sus bandejas: una línea por bandeja con su peor estado (sin preguntar a Meta).
  def overview
    findings = inboxes.map { |inbox| overview_finding(inbox) }
    if findings.empty?
      findings = [Support::Finding.new(code: 'channel.none', status: 'warn', title: 'No tienes bandejas',
                                       detail: 'No eres colaborador de ninguna bandeja.')]
    end
    Support::Report.new(check: 'channel', target: 'Tus bandejas', findings: findings)
  end

  # Si una bandeja no se pudo revisar, sigue en la lista (es suya) y las demás se revisan.
  def overview_finding(inbox)
    worst = Support::Report.new(check: 'channel', findings: inbox_findings(inbox, deep: false))
    problems = worst.problems.map(&:title)
    line(inbox, worst.status, problems.any? ? problems.join(' · ') : last_activity_text(inbox))
  rescue StandardError => e
    Rails.logger.error("[Support::Checks::Channels] inbox #{inbox.id}: #{e.class} #{e.message}")
    line(inbox, 'unknown', 'No se pudo revisar en este momento.')
  end

  def line(inbox, status, detail)
    Support::Finding.new(code: "channel.#{type_of(inbox)}.overview", status: status,
                         title: "«#{inbox.name}» (#{type_name(inbox)})", detail: detail)
  end

  def inbox_findings(inbox, deep:)
    findings = [type_finding(inbox)]
    findings.concat(connection_findings(inbox))
    last = Support::LastMessage.new(inbox)
    findings << inbound_finding(inbox, last.at(:incoming))
    findings << outbound_finding(inbox, last.at(:outgoing))
    findings << failed_finding(inbox)
    findings.concat(email_findings(inbox) + email_config(inbox)) if type_of(inbox) == 'email'
    findings.concat(live_findings(inbox)) if deep
    findings.compact
  end

  def type_of(inbox) = inbox.channel_type.to_s.demodulize.underscore
  def type_name(inbox) = self.class.type_name(inbox)

  def code(inbox, key) = "channel.#{type_of(inbox)}.#{key}"
  def where(key, inbox) = format(texts.dig('where', key), inbox: inbox.name)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def type_finding(inbox)
    provider = inbox.channel.try(:provider).presence
    Support::Finding.new(code: code(inbox, 'type'), status: 'ok', title: "Bandeja de #{type_name(inbox)}",
                         detail: (provider && "Proveedor: #{provider}"))
  end

  # Facebook, Instagram, WhatsApp, TikTok y correo cuentan sus errores de autorización (Reauthorizable).
  def connection_findings(inbox)
    channel = inbox.channel
    return [] unless channel.respond_to?(:reauthorization_required?)

    if channel.reauthorization_required?
      return [Support::Finding.new(code: code(inbox, 'reauthorization_required'), status: 'fail',
                                   title: 'La bandeja se desconectó y pide volver a conectarla',
                                   detail: 'Mientras tanto no recibe ni envía mensajes.',
                                   action: format(texts['reconnect'], name: type_name(inbox)), where: where('settings', inbox))]
    end

    errors = channel.authorization_error_count
    return [] if errors.zero?

    [Support::Finding.new(code: code(inbox, 'authorization_errors'), status: 'warn',
                          title: "La conexión ha fallado #{errors} #{errors == 1 ? 'vez' : 'veces'} hace poco",
                          detail: 'Si sigue fallando, la bandeja pedirá volver a conectarla.')]
  end

  def inbound_finding(inbox, last)
    return inbound_unknown(inbox) if last == :unknown

    quiet = QUIET_SKIP.exclude?(type_of(inbox))
    if last.nil?
      return Support::Finding.new(code: code(inbox, 'no_inbound'), status: quiet ? 'warn' : 'ok',
                                  title: 'Esta bandeja nunca ha recibido mensajes')
    end
    if quiet && last < QUIET_AFTER.ago
      return Support::Finding.new(code: code(inbox, 'quiet'), status: 'warn', title: "No ha llegado nada desde el #{at(last)}",
                                  detail: 'Puede ser que nadie haya escrito, o que la bandeja dejó de recibir: revisa lo demás.')
    end

    Support::Finding.new(code: code(inbox, 'last_inbound'), status: 'ok', title: "Último mensaje recibido: #{at(last)}")
  end

  # No se alcanzó a revisar toda la bandeja: no se dice «nunca».
  def inbound_unknown(inbox)
    Support::Finding.new(code: code(inbox, 'inbound_unknown'), status: 'unknown',
                         title: "Sin mensajes de clientes en sus #{Support::LastMessage::RECENT_CONVERSATIONS} conversaciones más recientes",
                         detail: 'Puede tener mensajes en conversaciones anteriores.')
  end

  def outbound_finding(inbox, last)
    return if last.nil? || last == :unknown

    Support::Finding.new(code: code(inbox, 'last_outbound'), status: 'ok', title: "Último mensaje enviado: #{at(last)}")
  end

  # Por el índice de cuenta y fecha, no por bandeja (Message no tiene índice bandeja + fecha).
  def failed_finding(inbox)
    count = Message.where(account_id: @account.id, created_at: @days.days.ago.., message_type: :outgoing)
                   .where(inbox_id: inbox.id, status: :failed).count
    return if count.zero?

    Support::Finding.new(code: code(inbox, 'failed_messages'), status: 'warn',
                         title: "#{count} #{count == 1 ? 'mensaje no salió' : 'mensajes no salieron'} en los últimos #{@days} días",
                         detail: 'La revisión de mensajes dice por qué fue cada uno.')
  end

  def last_activity_text(inbox)
    last = inbox.conversations.maximum(:last_activity_at)
    last ? "Última actividad: #{at(last)}" : 'Sin actividad'
  end

  # ---- correo ----
  def email_findings(inbox)
    channel = inbox.channel
    return [forward_only(inbox, channel)] unless channel.imap_enabled?

    status = Support::ImapStatus.read(inbox.id)
    return [imap_unknown(inbox)] if status.nil?
    return [imap_error(inbox, status)] unless status['ok']

    last = Time.zone.parse(status['at'])
    if last < IMAP_STALE.ago
      return [Support::Finding.new(code: code(inbox, 'imap_stale'), status: 'warn', title: "No ha leído tu buzón desde el #{at(last)}",
                                   detail: 'Normalmente se lee cada minuto: puede ser una falla del sistema.')]
    end

    [Support::Finding.new(code: code(inbox, 'imap_ok'), status: 'ok', title: "Leyó tu buzón el #{at(last)} sin errores")]
  end

  def email_config(inbox) = Support::Checks::EmailConfig.new(inbox.channel, where: where('imap', inbox)).findings

  def forward_only(inbox, channel)
    Support::Finding.new(code: code(inbox, 'forward_only'), status: 'ok', title: 'Esta bandeja no lee un buzón',
                         detail: "Solo recibe lo que se reenvía a #{channel.forward_to_email}. Si no llegan correos, revisa " \
                                 'que tu correo tenga activado el reenvío a esa dirección.')
  end

  def imap_unknown(inbox)
    Support::Finding.new(code: code(inbox, 'imap_unknown'), status: 'unknown', title: 'Todavía no hay registro de la lectura del buzón',
                         detail: 'Se empezó a guardar con esta versión; revisa de nuevo en unos minutos.', where: where('imap', inbox))
  end

  def imap_error(inbox, status)
    kind = status['kind'].presence_in(%w[auth connection ssl other]) || 'other'
    since = status['first_error_at'] && Time.zone.parse(status['first_error_at'])
    last_ok = status['last_ok_at'] && Time.zone.parse(status['last_ok_at'])
    detail = [status['error'], since && "falla desde el #{at(since)}", last_ok && "última lectura buena: #{at(last_ok)}"].compact
    Support::Finding.new(code: code(inbox, "imap_#{kind}"), status: 'fail', title: texts.dig('imap', kind, 'title'),
                         detail: detail.join(' · '), action: texts.dig('imap', kind, 'action'), where: where('imap', inbox))
  end

  # ---- los demás canales: se le pregunta al proveedor, y si alguien del equipo está en la bandeja ----
  def live_findings(inbox)
    meta = whatsapp_cloud?(inbox) ? whatsapp_findings(inbox) + Support::MetaNotices.new(inbox.channel, zone: @zone).findings : []
    live = meta + Support::Checks::ChannelLive.new(inbox, zone: @zone, where: where('settings', inbox),
                                                          reconnect: format(texts['reconnect'], name: type_name(inbox))).findings
    return live if inbox.inbox_members.exists? || type_of(inbox) == 'internal'

    live << Support::Finding.new(code: code(inbox, 'no_members'), status: 'warn', title: 'Nadie del equipo está en esta bandeja',
                                 detail: 'Los mensajes llegan, pero solo los ven los Administradores.',
                                 action: 'Agrega a quienes la atienden en «Colaboradores».', where: where('settings', inbox))
  end

  # ---- WhatsApp Cloud: el Diagnóstico completo (pregunta a Meta) ----
  def whatsapp_cloud?(inbox) = type_of(inbox) == 'whatsapp' && inbox.channel.provider == 'whatsapp_cloud'

  # Con los motivos de los envíos fallidos («3 · Pasaron más de 24 horas…»), como en la pestaña.
  def health_detail(check) = [check[:detail], *Array(check[:lines]).first(3)].compact_blank.join(' · ').presence

  def whatsapp_findings(inbox)
    result = I18n.with_locale(:es) { Whatsapp::HealthCheckService.new(inbox).perform }
    result[:checks].map do |check|
      next Support::Checks::ChannelLive.meta_app if check.values_at(:key, :status) == %w[app fail]

      action = check[:action] && texts.dig('whatsapp_actions', check[:action])
      Support::Finding.new(code: code(inbox, check[:key]), status: check[:status], title: check[:title], detail: health_detail(check),
                           action: action, where: (where('whatsapp_health', inbox) if action))
    end
  rescue StandardError => e
    [Support::Finding.new(code: code(inbox, 'health_unavailable'), status: 'unknown', title: 'No se pudo correr el diagnóstico con Meta',
                          detail: e.message.to_s.truncate(200))]
  end
end
