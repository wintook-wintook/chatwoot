# frozen_string_literal: true

# T-D26 (docs/dali_terceros_y_correo_plan.md §11): Meta cuenta el límite diario por empresa, no por número. Aquí, las bandejas que
# comparten el de este inbox:
#   - las de la misma cuenta de WhatsApp (WABA), estén en la cuenta del sistema que estén;
#   - las de la misma cuenta del sistema cuya WABA es de la misma empresa en Meta.
# Si Meta no dice de quién es la WABA, solo cuentan las de la misma WABA.
class TrackingDispatch::MetaPool
  CACHE_TTL = 24.hours

  def self.inbox_ids(inbox) = new(inbox).inbox_ids

  def initialize(inbox)
    @inbox = inbox
    @channel = inbox.channel
  end

  # Ordenadas, para que las que comparten den la misma lista.
  def inbox_ids
    waba = waba_of(@channel) if @channel.is_a?(Channel::Whatsapp)
    return [@inbox.id] if waba.blank?

    channels = cloud.where("provider_config->>'business_account_id' = ?", waba).to_a | same_company(waba)
    (Inbox.where(channel_type: 'Channel::Whatsapp', channel_id: channels.map(&:id)).pluck(:id) | [@inbox.id]).sort
  end

  private

  def cloud = Channel::Whatsapp.where(provider: 'whatsapp_cloud')

  def waba_of(channel) = channel.provider_config['business_account_id']

  def same_company(waba)
    others = cloud.where(account_id: @channel.account_id).reject { |channel| waba_of(channel).blank? || waba_of(channel) == waba }
    return [] if others.empty?

    owner = owner_of(@channel)
    owner ? others.select { |channel| owner_of(channel) == owner } : []
  end

  # skip_nil: si Meta no contesta, se vuelve a preguntar en la siguiente vuelta.
  def owner_of(channel)
    Rails.cache.fetch("tracking_dispatch:waba_owner:#{waba_of(channel)}", expires_in: CACHE_TTL, skip_nil: true) { fetch_owner(channel) }
  end

  def fetch_owner(channel)
    config = channel.provider_config
    base = config['url'].presence || ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')
    response = HTTParty.get("#{base}/v20.0/#{config['business_account_id']}", query: { fields: 'owner_business_info' },
                                                                              headers: { 'Authorization' => "Bearer #{config['api_key']}" },
                                                                              timeout: 10)
    response.success? ? response.dig('owner_business_info', 'id') : nil
  rescue StandardError => e
    Rails.logger.warn "[TrackingDispatch::MetaPool] inbox #{@inbox.id}: #{e.message}"
    nil
  end
end
