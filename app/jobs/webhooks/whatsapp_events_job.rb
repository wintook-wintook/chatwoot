class Webhooks::WhatsappEventsJob < ApplicationJob
  include WhatsappChannelLookup # diag/llamadas_whatsapp: compartido con WhatsappCallEventsJob
  queue_as :low
  retry_on ActiveRecord::RecordNotFound, wait: 30.seconds, attempts: 5

  def perform(params = {})
    # @waba_templates — ciclo de vida de plantilla (message_template_*) antes de los mensajes. Va antes de buscar la bandeja:
    # estos avisos son de la cuenta de WhatsApp y Meta no manda en ellos el número (W0, docs/dali_terceros_y_correo_plan.md §8).
    return apply_template_changes(params) if template_lifecycle_change?(params)

    return store_account_notices(params) if account_notice?(params)

    channel = find_channel_from_whatsapp_business_payload(params)
    return if channel_is_inactive?(channel)

    Rails.logger.info "Processing params: #{params.inspect}"

    deliver(channel, params)
  end

  private

  def deliver(channel, params)
    # coexistencia — mensajes respondidos desde la Business App (móvil) → salientes en Chatwoot.
    # Se activa por cuenta desde el super admin (feature whatsapp_coexistence).
    if coexistence_echo?(params) && channel.provider == 'whatsapp_cloud' && coexistence_enabled?(channel)
      return Whatsapp::EchoMessageService.new(inbox: channel.inbox, params: params).perform
    end

    case channel.provider
    when 'whatsapp_cloud'
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform
    when 'unoapi'
      Whatsapp::IncomingMessageUnoapiService.new(inbox: channel.inbox, params: params).perform
    else
      Whatsapp::IncomingMessageService.new(inbox: channel.inbox, params: params).perform
    end
  end

  # W2 (docs/dali_terceros_y_correo_plan.md §8): lo que Meta avisa de la cuenta de WhatsApp. Tampoco trae el número de la bandeja.
  def account_notice?(params)
    params[:entry].present? && WhatsappAccountNotice::FIELDS.key?(params[:entry].first[:changes]&.first&.dig(:field).to_s)
  end

  def store_account_notices(params)
    params[:entry].each do |entry|
      next if find_channels_by_waba(entry[:id]).empty?

      notices = Array(entry[:changes]).select { |change| WhatsappAccountNotice::FIELDS.key?(change[:field].to_s) }
      notices.each { |change| WhatsappAccountNotice.store!(entry[:id], change, entry[:time]) }
    end
  end

  # ¿Es un webhook de ciclo de vida de plantilla?
  def template_lifecycle_change?(params)
    params[:entry].present? && template_change?(params[:entry].first[:changes]&.first)
  end

  def template_change?(change) = change.present? && change[:field].to_s.start_with?('message_template_')

  # Meta puede juntar varios avisos, y una cuenta de WhatsApp puede tener varias bandejas: se aplica a todas las suyas.
  def apply_template_changes(params)
    params[:entry].each do |entry|
      changes = Array(entry[:changes]).select { |change| template_change?(change) }
      template_channels(entry, params).product(changes).each do |channel, change|
        Whatsapp::TemplateWebhookService.new(channel, change).perform
      end
    end
  end

  def template_channels(entry, params)
    channels = find_channels_by_waba(entry[:id])
    channels = [find_channel_from_whatsapp_business_payload(params)] if channels.empty?
    channels.reject { |channel| channel_is_inactive?(channel) }
  end

  # ¿El webhook trae echoes de coexistencia (mensajes enviados desde el móvil)?
  def coexistence_echo?(params)
    return false if params[:entry].blank?

    value = params[:entry].first[:changes]&.first&.dig(:value)
    value.present? && value[:message_echoes].present?
  end

  # La coexistencia se habilita por cuenta desde el super admin.
  def coexistence_enabled?(channel)
    channel.account.feature_enabled?('whatsapp_coexistence')
  end
end
