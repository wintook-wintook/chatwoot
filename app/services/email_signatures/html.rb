# frozen_string_literal: true

# Firmas de correo — el HTML de una firma (EmailSignature): tablas y estilos en línea, que es lo que pintan igual Gmail,
# Outlook y el celular. Las imágenes llevan su dirección; al mandar el correo, ConversationReplyMailerAttachments las mete
# dentro (cid). Todo lo que escribió la persona va escapado.
#
#   EmailSignatures::Html.new(signature).render                    la completa (campañas)
#   EmailSignatures::Html.new(signature, banner: false).render     sin banner (las respuestas)
class EmailSignatures::Html
  FONT = 'font-family:Arial,Helvetica,sans-serif;'
  GRAY = '#5f6b7a'
  SOCIAL_NAMES = { 'facebook' => 'Facebook', 'instagram' => 'Instagram', 'linkedin' => 'LinkedIn', 'tiktok' => 'TikTok',
                   'youtube' => 'YouTube' }.freeze
  # Ancho de cada imagen (px): la foto o el logo, la firma que es una sola imagen y el banner.
  WIDTHS = { side: 96, top: 140, whole: 480, banner: 480 }.freeze

  # pictures: { image: 'data:…', banner: 'data:…' } las que se acaban de escoger y aún no se guardan (vista previa).
  def initialize(signature, banner: true, pictures: {})
    @signature = signature
    @data = signature.data.to_h
    @banner = banner
    @pictures = pictures.compact_blank
  end

  def render
    parts = [body, (banner_html if @banner), final_text].compact_blank
    return '' if parts.empty?

    # rubocop:disable Rails/OutputSafety
    %(<div data-firma="1" style="margin:18px 0 8px;#{FONT}font-size:13px;line-height:1.5;color:#{GRAY};">#{parts.join}</div>).html_safe
    # rubocop:enable Rails/OutputSafety
  end

  private

  def esc(text) = ERB::Util.html_escape(text.to_s).to_str

  def color = @signature.color

  def body
    case @signature.layout
    when 'image' then linked(picture(:image, :whole), @data['image_link'])
    when 'top' then [linked(picture(:image, :top), @data['image_link']),
                     lines].compact_blank.join('<div style="height:8px;line-height:8px;">&nbsp;</div>')
    when 'left' then side_by_side
    else lines
    end
  end

  def side_by_side
    image = linked(picture(:image, :side), @data['image_link'])
    return lines if image.blank?

    <<~HTML.squish
      <table role="presentation" cellspacing="0" cellpadding="0" border="0"><tr>
        <td valign="top" style="padding:0 14px 0 0;">#{image}</td>
        <td valign="top" style="padding:0 0 0 14px;border-left:2px solid #{color};#{FONT}font-size:13px;line-height:1.5;color:#{GRAY};">#{lines}</td>
      </tr></table>
    HTML
  end

  def lines
    role = [@data['role'], @data['company']].compact_blank.map { |t| esc(t) }.join(' · ')
    rows = [@data['person'].present? && %(<strong style="font-size:15px;color:#{color};">#{esc(@data['person'])}</strong>), role,
            contact_line, web_line, esc(@data['address']), social_line]
    rows.compact_blank.map { |row| "<div>#{row}</div>" }.join
  end

  def contact_line
    phone = @data['phone'].presence && anchor("tel:#{digits(@data['phone'])}", "Tel. #{@data['phone']}")
    whatsapp = @data['whatsapp'].presence && anchor("https://wa.me/#{wa_number}", "WhatsApp #{@data['whatsapp']}")
    [phone, whatsapp].compact_blank.join(' · ')
  end

  def web_line
    mail = @data['email'].presence && anchor("mailto:#{@data['email']}", @data['email'])
    site = @data['website'].presence && anchor(@data['website'], @data['website'].sub(%r{\Ahttps?://(www\.)?}i, '').chomp('/'))
    [mail, site].compact_blank.join(' · ')
  end

  def social_line = SOCIAL_NAMES.filter_map { |key, name| anchor(@data[key], name) if @data[key].present? }.join(' · ')

  def anchor(url, text) = %(<a href="#{esc(url)}" target="_blank" style="color:#{color};font-size:13px;text-decoration:none;">#{esc(text)}</a>)

  def digits(text) = text.to_s.gsub(/[^\d+]/, '')

  # 10 dígitos: es de México.
  def wa_number
    number = digits(@data['whatsapp']).delete('+')
    number.length == 10 ? "52#{number}" : number
  end

  def banner_html
    image = linked(picture(:banner, :banner), @data['banner_link'])
    image.present? ? %(<div style="margin-top:12px;">#{image}</div>) : nil
  end

  def final_text
    text = @data['final_text']
    %(<div style="margin-top:12px;font-size:11px;line-height:1.4;color:#8a94a0;">#{esc(text).gsub("\n", '<br>')}</div>) if text.present?
  end

  def picture(key, size)
    url = @pictures[key].presence || stored(key, size)
    return if url.blank?

    alt = esc([@data['company'], @data['person']].compact_blank.first || @signature.name)
    width = WIDTHS[size]
    %(<img src="#{esc(url)}" title="#{alt}" alt="#{alt}" width="#{width}" ) +
      %(style="display:block;width:#{width}px;max-width:100%;height:auto;border:0;">)
  end

  def stored(key, size)
    file = key == :image ? @signature.picture : @signature.banner
    return unless file&.attached?

    "#{ENV.fetch('FRONTEND_URL', '').chomp('/')}#{Rails.application.routes.url_helpers.rails_blob_path(file, only_path: true)}?w=#{WIDTHS[size]}"
  end

  def linked(image, url) = image.present? && url.present? ? %(<a href="#{esc(url)}" target="_blank">#{image}</a>) : image
end
