# frozen_string_literal: true

# Campaña por correo — cómo se guarda cada correo del editor (touches['emails'][n]): su texto (markdown, el que sale), los
# bloques (para volver a abrirlo igual) y sus archivos (TrackingCampaigns::EmailFiles). También los acomoda al duplicar
# la campaña y quita los que ya ningún correo usa.
module TrackingCampaigns::EmailDraft
  MAX_BODY = TrackingCampaigns::Motor2Brief::MAX_BODY
  BLOCKS = %w[heading text button image].freeze
  Files = TrackingCampaigns::EmailFiles

  module_function

  def clean(raw)
    { 'body' => text(raw['body']), 'blocks' => Array(raw['blocks']).first(30).filter_map { |b| block(b.to_h) },
      'clicked_body' => text(raw['clicked_body']).presence }.merge(files(raw), TrackingCampaigns::EmailRepeats.clean(raw)).compact
  end

  def text(value) = value.to_s.strip.first(MAX_BODY)

  # Adjuntos e imágenes insertadas; sin 'files', la campaña es de antes.
  def files(raw)
    { 'files' => (Array(raw['files']).map(&:to_i).uniq.first(10) if raw.key?('files')),
      'image_text' => raw['image_text'].to_s.presence_in(Files::IMAGE_TEXTS) }
  end

  def block(raw)
    return unless BLOCKS.include?(raw['type'])

    { 'type' => raw['type'], 'text' => raw['text'].to_s.first(MAX_BODY), 'url' => raw['url'].to_s.strip.first(2000) }.merge(image(raw))
  end

  # El bloque «Imagen» con un archivo subido: cuál, su tamaño y a dónde lleva.
  def image(raw)
    return {} unless raw['type'] == 'image' && raw['file'].present?

    { 'file' => raw['file'].to_i, 'width' => raw['width'].to_s.presence_in(Files::WIDTHS.keys) || 'medium',
      'link' => raw['link'].to_s.strip.first(2000).presence }.compact
  end

  # Al duplicar: los correos de la copia apuntan a sus propios archivos. ids: { id de antes => el nuevo }.
  def remap!(campaign, ids)
    return if ids.empty?

    emails = Array(campaign.touches.to_h['emails']).map { |email| remapped(email, ids) }
    campaign.update!(touches: campaign.touches.merge('emails' => emails))
  end

  def remapped(email, ids)
    body = email['body'].to_s.gsub(Files::REF) { swap(Regexp.last_match, ids) }
    blocks = Array(email['blocks']).map { |b| b['file'] ? b.merge('file' => ids[b['file'].to_i]) : b }
    files = email['files']&.filter_map { |id| ids[id.to_i] }
    email.merge({ 'body' => body, 'blocks' => blocks, 'files' => files }.compact)
  end

  def swap(match, ids) = "archivo:#{ids[match[1].to_i] || 0}#{"/#{match[2]}" if match[2]}"

  # Los que se subieron desde un correo y ya ninguno usa.
  def prune!(campaign)
    campaign.files.where("rules ->> 'email' = 'true'").where('ai_agent_attachments.created_at < ?', 1.hour.ago)
            .where.not(id: Files.used_ids(campaign)).destroy_all
  end
end
