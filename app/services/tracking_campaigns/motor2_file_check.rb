# frozen_string_literal: true

# Campaña con IA — la parte de la revisión antes de lanzar (Motor2Check) que mira las imágenes y archivos de la
# campaña: que cada uno tenga cuándo va y que ese momento pueda pasar con como está armada la campaña.
#   interest → la primera muestra de interés (información, «le interesa», cotizar, pide la liga, ya lo hizo); en correo,
#              adjunta al primer correo; en Invitar, cuando pide la información del evento · confirm → cuando lo logra:
#              Invitar al confirmar; Ofrecer y Reactivar al agendar o decir que ya compró; Recordar al decir que pagó
#              (también con la palabra clave). Con «le interesa → pasa a quien sigue» no hay ese momento ·
#   ask → cuando lo pida o le sirva · first → desde el primer envío: va con el toque 1 (en correo, adjunto al primer
#   correo; en WhatsApp solo si el toque sale como mensaje con la ventana abierta: con plantilla no va).
class TrackingCampaigns::Motor2FileCheck
  def initialize(campaign)
    @campaign = campaign
    @kind = campaign.brief.to_h['kind']
  end

  def call
    return [] if @kind == 'communicate' # sin la pestaña de archivos

    by_mail = TrackingCampaigns::EmailFiles.on?(@campaign)
    used = by_mail ? TrackingCampaigns::EmailFiles.used_ids(@campaign) : []
    @campaign.offer_files.for_talk.reject { |file| used.include?(file.id) }.filter_map { |file| problem(file) }
  end

  private

  def problem(file)
    rules = file.rules.to_h
    moments = %w[first interest confirm ask].select { |k| rules[k] }
    text = text_for(moments) || first_text(moments)
    text && { key: :"file_#{file.id}", level: 'warning', text: "«#{file.name}»: #{text}" }
  end

  def text_for(moments)
    return 'no tiene cuándo va; nunca se manda. Márcale un momento.' if moments.empty?
    return nil if moments.intersect?(%w[ask first]) # «Cuando lo pida» y «Desde el primer envío»: siempre pueden salir

    wrong_moment unless moments.intersect?(own_moments)
  end

  def wrong_moment
    return 'en una encuesta no hay interés ni confirmación; márcale «Cuando lo pida».' if survey?
    return 'con «le interesa → pasa a quien sigue» la campaña no llega a ese momento (lo cierra quien sigue); márcale otro.' if relay?

    'su momento no aplica a este tipo de campaña; márcale otro.'
  end

  def own_moments
    return [] if survey?

    relay? ? %w[interest] : %w[interest confirm]
  end

  # WhatsApp: el primer toque casi siempre sale como plantilla (ventana cerrada) y ahí no va el archivo.
  def first_text(moments)
    return nil unless moments.include?('first') && @campaign.inbox&.whatsapp?
    return nil if moments.intersect?(%w[interest ask]) && @kind != 'communicate'
    return NO_FLYER if @kind == 'communicate'

    'va «desde el primer envío», pero en WhatsApp la apertura suele salir como plantilla y ahí no va: ponlo en el ' \
      'encabezado de la plantilla o márcale también «Cuando muestre interés».'
  end

  NO_FLYER = 'por WhatsApp el mensaje sale con su plantilla y este archivo NO va con él: ponlo en el encabezado de la plantilla.'

  def relay? = TrackingCampaigns::CampaignKit.goal(@kind, @campaign.brief.to_h['offer_goal']) == 'relay'

  def survey? = @kind == 'survey'
end
