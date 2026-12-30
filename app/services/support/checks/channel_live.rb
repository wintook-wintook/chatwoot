# Mejoras del agente de soporte · F7 (docs/mejoras_agente_soporte_plan.md): le pregunta en vivo al proveedor si la bandeja
# de verdad está conectada, como el Diagnóstico de WhatsApp Cloud (Whatsapp::HealthCheckService), para las demás:
#   Telegram   el bot existe, su webhook apunta a nosotros y Telegram no reporta errores al entregarnos
#   Facebook   la página sigue suscrita a nuestra app y su permiso vale
#   Instagram  la cuenta está suscrita y su permiso no ha vencido
#   TikTok     el permiso de renovación y el webhook de la app
#   Twilio     las credenciales
# Solo lee. Si el proveedor no contesta, el hallazgo es «unknown»: nunca truena ni enseña tokens (la URL del webhook de
# Telegram y los errores de red pueden traerlo).
class Support::Checks::ChannelLive
  TYPES = %w[telegram facebook_page instagram tiktok twilio_sms].freeze
  TIMEOUT = 8
  FACEBOOK_API = 'https://graph.facebook.com/v22.0/me/subscribed_apps'.freeze
  RECENT_ERROR = 1.day
  OURS = 'No es algo que tú hayas hecho: lo revisamos nosotros. Levanta un caso a soporte.'.freeze

  # Se corrige en Super Admin, que el cliente no ve: es falla nuestra (Support::SystemFault le abre su caso).
  def self.meta_app
    Support::Finding.new(code: Support::SystemFault::META_APP, status: 'fail', title: 'La conexión del sistema con Meta está mal configurada',
                         detail: 'Mientras se corrige, «Reconectar con Meta» no funciona.', action: OURS)
  end

  def initialize(inbox, reconnect:, where:, zone: Time.zone)
    @inbox = inbox
    @channel = inbox.channel
    @type = inbox.channel_type.to_s.demodulize.underscore
    @texts = { action: reconnect, where: where }
    @zone = zone
  end

  def findings
    return [] unless TYPES.include?(@type)

    Array(send(@type)).compact
  rescue StandardError => e
    Rails.logger.warn("[Support::Checks::ChannelLive] inbox #{@inbox.id}: #{e.class}")
    [finding('live_unavailable', 'unknown', 'El proveedor del canal no contestó la revisión', detail: 'Se puede intentar de nuevo en unos minutos.')]
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "channel.#{@type}.#{key}", status: status, title: title, **)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def get(url, **query) = HTTParty.get(url, query: query, timeout: TIMEOUT)

  def telegram
    response = get("#{@channel.telegram_api_url}/getWebhookInfo")
    if [401, 404].include?(response.code)
      return finding('token_rejected', 'fail', 'Telegram ya no reconoce el token del bot',
                     detail: 'El bot se borró o su token cambió en BotFather: no recibe ni envía.', **@texts)
    end
    return finding('live_unavailable', 'unknown', 'Telegram no contestó la revisión') unless response.success?

    info = response.parsed_response['result'].to_h
    telegram_webhook(info['url'].to_s) || telegram_delivery(info)
  end

  def telegram_webhook(url)
    ours = "#{ENV.fetch('FRONTEND_URL', '').chomp('/')}/webhooks/telegram/"
    return if url.start_with?(ours)

    title = url.blank? ? 'El bot no tiene a dónde mandar los mensajes' : 'El bot manda los mensajes a otro sistema, no a esta bandeja'
    finding('webhook', 'fail', title,
            detail: 'Un bot de Telegram solo entrega a un lugar a la vez: si se conectó en otra plataforma, aquí deja de recibir.', **@texts)
  end

  def telegram_delivery(info)
    failed_at = info['last_error_date'].to_i.positive? ? Time.zone.at(info['last_error_date'].to_i) : nil
    pending = info['pending_update_count'].to_i
    if failed_at && failed_at > RECENT_ERROR.ago && pending.positive?
      return finding('delivery_errors', 'fail', "Telegram no ha podido entregarnos #{pending} mensajes",
                     detail: "Último error el #{at(failed_at)}: #{info['last_error_message'].to_s.truncate(150)}", action: OURS)
    end

    finding('webhook', 'ok', 'Telegram nos entrega los mensajes de este bot')
  end

  def facebook_page
    secret = GlobalConfigService.load('FB_APP_SECRET', '')
    proof = secret.present? ? { appsecret_proof: OpenSSL::HMAC.hexdigest('SHA256', secret, @channel.page_access_token) } : {}
    response = get(FACEBOOK_API, access_token: @channel.page_access_token, **proof)
    body = response.parsed_response.to_h
    return facebook_error(body['error'].to_h) unless response.success?

    app_id = GlobalConfigService.load('FB_APP_ID', '').to_s
    subscribed = Array(body['data']).any? { |app| app['id'].to_s == app_id }
    return finding('webhook', 'ok', 'Facebook nos manda los mensajes de la página') if subscribed

    finding('webhook', 'fail', 'Facebook no nos está mandando los mensajes de la página',
            detail: 'La página ya no está suscrita a la app de Kontrolya.', **@texts)
  end

  # 190: el permiso venció o lo quitaron. Lo demás (p. ej. appsecret_proof) no es del usuario.
  def facebook_error(error)
    if error['code'].to_i == 190
      return finding('token_rejected', 'fail', 'Facebook rechazó el permiso de la página',
                     detail: 'Venció, cambió la contraseña o se quitó el permiso: no recibe ni envía.', **@texts)
    end

    finding('live_unavailable', 'unknown', 'Facebook no dejó hacer la revisión', detail: error['message'].to_s.truncate(150).presence)
  end

  def instagram
    if @channel.expires_at&.past?
      return finding('token_expired', 'fail', "El permiso de Instagram venció el #{at(@channel.expires_at)}",
                     detail: 'Sin él no recibe ni envía.', **@texts)
    end
    return finding('webhook', 'ok', 'Instagram nos manda los mensajes de esta cuenta') if @channel.webhook_subscribed?

    finding('webhook', 'warn', 'No se pudo confirmar que Instagram nos mande los mensajes',
            detail: 'La cuenta no aparece suscrita a la app de Kontrolya.', **@texts)
  end

  def tiktok
    if @channel.refresh_token_expires_at&.past?
      return finding('token_expired', 'fail', "El permiso de TikTok venció el #{at(@channel.refresh_token_expires_at)}",
                     detail: 'Sin él no recibe ni envía.', **@texts)
    end

    data = Tiktok::AuthClient.webhook_callback['data']
    urls = Array.wrap(data.is_a?(Hash) ? data['list'] : data).filter_map { |entry| entry['callback_url'] }
    return finding('webhook', 'ok', 'TikTok nos manda los mensajes') if urls.include?(Tiktok::AuthClient.webhook_url)

    finding('webhook', 'fail', 'TikTok no nos está mandando los mensajes', action: OURS)
  end

  def twilio_sms
    Timeout.timeout(TIMEOUT) { @channel.send(:client).messages.list(limit: 1) }
    finding('credentials', 'ok', 'Twilio acepta las credenciales de la bandeja',
            detail: 'Que Twilio nos mande los mensajes se configura en su consola (la URL del webhook del número): desde aquí no se puede revisar.')
  rescue Twilio::REST::RestError => e
    raise unless [401, 403].include?(e.status_code)

    finding('credentials', 'fail', 'Twilio rechazó las credenciales de la bandeja',
            detail: 'El Account SID o el Auth Token cambiaron, o la cuenta de Twilio está suspendida.',
            action: 'Revisa en Twilio que la cuenta esté activa y pon aquí el Auth Token vigente.', where: @texts[:where])
  end
end
