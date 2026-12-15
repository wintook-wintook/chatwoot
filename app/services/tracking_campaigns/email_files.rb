# frozen_string_literal: true

# Campaña por correo — las dos formas de llevar un archivo, como en Gmail (2026-12-14):
#   insertar  un bloque «Imagen» del correo: se ve al abrirlo, donde se puso. En el texto va como
#             ![descripción](archivo:ID/ancho), con liga si la tiene; al mandarlo se cambia por la dirección de la imagen
#             (#expand) y ConversationReplyMailerAttachments la mete dentro del correo.
#   adjuntar  touches['emails'][n]['files'] = [ids]: llega solo como adjunto, aunque sea una imagen.
# Los archivos son los de la campaña (AiAgentAttachment); los subidos desde el correo llevan rules['email'] y la IA no los
# ofrece en la plática.
#
# Comunicar, Invitar, Vender productos, Generar citas, Recordar y Encuesta (KINDS; Recordar y Encuesta desde 2026-12-15).
# Las que se guardaron antes (sin 'files') siguen mandando los de «Desde el primer envío» con el primer correo
# (ContactTrackings::AttemptFiles).
module TrackingCampaigns::EmailFiles
  KINDS = %w[communicate invite offer appointments renew survey].freeze
  WIDTHS = { 'small' => 240, 'medium' => 480, 'full' => 600 }.freeze
  REF = %r{archivo:(\d+)(?:/(\d+))?}
  IMAGE = /!\[([^\]]*)\]\(#{REF}\)/
  LINKED = %r{\[#{IMAGE}\]\((https?://[^\s)]+)\)}
  ANY = Regexp.union(LINKED, IMAGE)
  MAX_BYTES = 10.megabytes
  # Solo hay imágenes en el correo: quién pone el texto.
  IMAGE_TEXTS = %w[below above none].freeze

  module_function

  def on?(campaign)
    return false unless campaign&.motor2? && campaign.inbox&.email? && KINDS.include?(campaign.brief.to_h['kind'])

    campaign.touches.to_h['emails'].to_a.first.to_h.key?('files')
  end

  # El correo n (1, 2…); en Comunicar, una repetición vacía es el primero.
  def email(campaign, number)
    TrackingCampaigns::CommunicateRepeats.email(campaign, Array(campaign.touches.to_h['emails']), number.to_i - 1).to_h
  end

  # Los que van solo adjuntos con el correo n.
  def attached(campaign, number) = find(campaign, email(campaign, number)['files'])

  # Las imágenes a la vista del correo n.
  def inserted(campaign, number) = find(campaign, email(campaign, number)['body'].to_s.scan(REF).map(&:first))

  def find(campaign, ids) = AiAgentAttachment.of_campaign(campaign).where(id: Array(ids)).order(:id).to_a

  # Todos los que usa algún correo.
  def used_ids(campaign)
    Array(campaign.touches.to_h['emails']).flat_map { |e| Array(e['files']) + e['body'].to_s.scan(REF).map(&:first) }.map(&:to_i).uniq
  end

  # Solo imágenes y eligieron que la IA escriba: el texto lo pone ella.
  def ai_writes?(email)
    %w[below above].include?(email['image_text']) && email['body'].to_s.match?(ANY) && email['body'].gsub(ANY, '').blank?
  end

  # El texto que escribió la IA con las imágenes arriba o abajo de él.
  def around(campaign, number, text)
    email = email(campaign, number)
    return text unless on?(campaign) && ai_writes?(email)

    (email['image_text'] == 'above' ? [text, email['body']] : [email['body'], text]).join("\n\n")
  end

  # archivo:ID → la dirección de la imagen; la liga de la imagen también cuenta sus clics.
  def expand(text, campaign, tracking: nil)
    return text unless text.to_s.include?('archivo:')

    files = AiAgentAttachment.of_campaign(campaign).where(id: text.scan(REF).map(&:first)).index_by(&:id)
    text.gsub(ANY) do |whole|
      alt, id, width, link = parts(whole)
      image = files[id.to_i] && "![#{alt}](#{url(files[id.to_i], width)} \"#{alt}\")"
      link && image ? "[#{image}](#{tracked(link, tracking)})" : image.to_s
    end.gsub(/\n{3,}/, "\n\n").strip
  end

  def parts(whole)
    found = LINKED.match(whole) || IMAGE.match(whole)
    [found[1].delete('"').strip, found[2], found[3], found[4]]
  end

  def tracked(link, tracking)
    tracking && TrackingCampaigns::ClickLink.host.present? ? TrackingCampaigns::ClickLink.tracked(link, tracking) : link
  end

  def url(file, width)
    address = Rails.application.routes.url_helpers.rails_blob_url(file.file, host: ENV.fetch('FRONTEND_URL', nil))
    "#{address}?w=#{width.presence || WIDTHS['medium']}"
  end

  # Para leerlo sin la imagen (Simular, lo que lee Dali).
  def readable(text) = text.to_s.gsub(ANY) { |whole| "🖼️ #{parts(whole).first.presence || 'Imagen'}" }

  # Cuánto pesa el correo n, y si pasa de lo que cabe.
  def bytes(campaign, number) = (attached(campaign, number) | inserted(campaign, number)).sum { |f| f.file.byte_size.to_i }

  def too_heavy?(campaign, number) = bytes(campaign, number) > MAX_BYTES

  # La revisión antes de lanzar (Motor2Check): [nivel, texto] o nil.
  def check(campaign, attempts)
    return unless on?(campaign)

    heavy = (1..attempts).select { |n| too_heavy?(campaign, n) }
    return if heavy.empty?

    ['warning', "Las imágenes y adjuntos del correo #{heavy.join(', ')} pesan más de 10 MB: lo que no quepa llega como liga."]
  end
end
