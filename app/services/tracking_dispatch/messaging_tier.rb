# frozen_string_literal: true

# ================================================================================
# proyecto@automatizacion_campanas — Fase 2: tope diario por nivel de Meta
# ================================================================================
# Meta limita a cuántos contactos se les puede escribir primero en 24 h según el nivel de la
# empresa: 250, 2K, 10K, 100K o ilimitado. Se consulta en la Graph API y se guarda en caché 6 horas.
#
# W0 (docs/dali_terceros_y_correo_plan.md §8): antes leía messaging_limit_tier, que Meta dejó
# obsoleto y llega vacío, así que no había tope. El nuevo es de toda la empresa (Business Manager):
# si tiene varios números, lo comparten, y aquí cada uno cuenta solo lo suyo.
#
# Devuelve nil (sin tope) si el canal no es WhatsApp Cloud, el nivel es ilimitado o la
# consulta falla: en ese caso se comporta como antes de la Fase 2.
# ================================================================================
class TrackingDispatch::MessagingTier
  TIERS = { 'TIER_50' => 50, 'TIER_250' => 250, 'TIER_1K' => 1_000, 'TIER_2K' => 2_000, 'TIER_10K' => 10_000,
            'TIER_100K' => 100_000 }.freeze
  FIELD = 'whatsapp_business_manager_messaging_limit'
  CACHE_TTL = 6.hours

  def self.daily_limit(inbox)
    new(inbox).daily_limit
  end

  def initialize(inbox)
    @inbox = inbox
    @channel = inbox&.channel
  end

  def daily_limit
    return unless @channel.is_a?(Channel::Whatsapp) && @channel.provider == 'whatsapp_cloud'

    # skip_nil: si la consulta falla, se vuelve a intentar en la siguiente vuelta.
    tier = Rails.cache.fetch("tracking_dispatch:tier:#{@inbox.id}", expires_in: CACHE_TTL, skip_nil: true) { fetch_tier }
    TIERS[tier]
  end

  private

  def fetch_tier
    config = @channel.provider_config
    base = config['url'].presence || ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')
    response = HTTParty.get("#{base}/v20.0/#{config['phone_number_id']}",
                            query: { fields: FIELD },
                            headers: { 'Authorization' => "Bearer #{config['api_key']}" }, timeout: 10)
    response.success? ? response[FIELD] : nil
  rescue StandardError => e
    Rails.logger.warn "[TrackingDispatch::MessagingTier] inbox #{@inbox.id}: #{e.message}"
    nil
  end
end
