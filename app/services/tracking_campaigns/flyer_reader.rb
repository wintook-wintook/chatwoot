# frozen_string_literal: true

# Campaña con IA · Ofrecer — «Leer el flyer con IA»: el vendedor NO ve las imágenes, así que lo que dice el flyer
# (qué es, precios, vigencia, condiciones) tiene que quedar escrito en la ficha. La IA lee la imagen y propone esos
# datos; la pantalla los pone en el formulario y la persona los revisa antes de guardar. No guarda nada.
#
#   TrackingCampaigns::FlyerReader.new(campaign).call(file)   file: un archivo de la campaña (AiAgentAttachment)
#   → { flyer: { name, price, promo_price, valid_until (AAAA-MM-DD), what_is, conditions, audience, more } }
#   · { error: '…' }
class TrackingCampaigns::FlyerReader < Cases::Ai::BaseService
  MAX_BYTES = 5.megabytes
  FIELDS = %w[name price promo_price valid_until what_is conditions audience more].freeze
  PROMPT = <<~TEXT
    Eres quien arma una campaña de ventas. Te paso el flyer de una oferta. Lee SOLO lo que dice el flyer y regresa JSON:
    { "name": nombre corto del producto o servicio que se ofrece,
      "price": precio normal (solo el número, sin signo ni comas; "" si no viene),
      "promo_price": precio de promoción u oferta (solo el número; "" si no viene),
      "valid_until": hasta qué fecha vale, como AAAA-MM-DD ("" si no viene; el año es %<year>s si no lo dice),
      "what_is": qué es y qué incluye, en 1 o 2 renglones,
      "conditions": condiciones, restricciones o forma de pago ("" si no hay),
      "audience": para quién es ("" si no lo dice),
      "more": otros datos útiles: teléfono, dirección, horario, existencias ("" si no hay) }
    Copia los datos tal cual; no inventes ni supongas lo que no se ve. Si hay varios productos, toma el principal y
    pon los demás en "more".
  TEXT

  def initialize(campaign)
    super(account: campaign.account)
    @campaign = campaign
  end

  def call(file)
    blob = file.file.attached? ? file.file.blob : nil
    problem = problem_with(blob)
    return { error: problem } if problem

    result = read(blob)
    return { error: 'La IA no pudo leer el flyer; intenta de nuevo o escribe los datos.' } unless result.is_a?(Hash)

    { flyer: clean(result) }
  rescue StandardError => e
    Rails.logger.warn("[FlyerReader] campaña #{@campaign.id}: #{e.class}: #{e.message}")
    { error: 'La IA no pudo leer el flyer; intenta de nuevo o escribe los datos.' }
  end

  private

  def model = AiModels::DALI

  def problem_with(blob)
    return 'Ese archivo no es una imagen: sube el flyer como JPG o PNG.' unless blob&.content_type.to_s.start_with?('image/')
    return 'La imagen pesa más de 5 MB.' if blob.byte_size > MAX_BYTES

    'La cuenta no tiene OpenAI conectado.' unless available?
  end

  def read(blob)
    data = "data:#{blob.content_type};base64,#{Base64.strict_encode64(blob.download)}"
    chat(system: format(PROMPT, year: Time.zone.today.year),
         user: [{ type: 'text', text: 'El flyer:' }, { type: 'image_url', image_url: { url: data } }],
         json: true, temperature: 0, max_tokens: 500)
  end

  def clean(raw)
    FIELDS.index_with { |k| raw[k].to_s.strip.first(k == 'more' ? 800 : 300) }.tap do |out|
      %w[price promo_price].each { |k| out[k] = number(out[k]) }
      out['valid_until'] = TrackingCampaigns::OfferProducts.valid_until(out['valid_until']).to_s
    end
  end

  def number(text)
    value = text.to_s.delete(',$ ')[/\d+(\.\d+)?/]
    value ? value.to_d.round(2).to_s('F') : ''
  end
end
