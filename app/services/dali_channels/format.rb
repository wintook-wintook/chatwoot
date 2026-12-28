# Dali Soporte por canales · C3 (docs/dali_soporte_canales_plan.md §4): cómo se ve una respuesta en cada canal.
#   format = DaliChannels::Format.new(inbox)
#   format.text('**Listo**: [Correo](/hc/…)')  → el texto como lo pinta ese canal, con las ligas completas
#   format.buttons(opciones)                   → [{ 'title', 'value' }] si TODAS caben enteras; si no, nil (van con números)
#   format.split(texto)                        → en partes que el canal acepta
class DaliChannels::Format
  LINK = /\[([^\]]+)\]\(([^)\s]+)\)/
  # Largo de un mensaje, con holgura. body: con botones, el de WhatsApp es más corto.
  LIMITS = { 'WhatsApp' => 4000, 'Telegram' => 3800, 'Messenger' => 1900, 'Instagram' => 850, 'TikTok' => 1900, 'LINE' => 4500 }.freeze
  TWILIO_LIMIT = 1500
  # canal → cuántos botones, letras por botón y largo del texto que los lleva
  BUTTONS = { 'WhatsApp' => [3, 20, 1000], 'Telegram' => [8, 40, 3800], 'Messenger' => [8, 20, 1900] }.freeze
  CUTS = ["\n\n", "\n", ' '].freeze
  VALUE_BYTES = 64 # lo que Telegram regresa al presionar

  def initialize(inbox)
    @inbox = inbox
    @channel = SupportChannelLink.channel_name(inbox)
  end

  def text(markdown)
    return markdown.to_s.gsub(LINK) { "[#{Regexp.last_match(1)}](#{full(Regexp.last_match(2))})" } if @channel == 'Telegram' # él convierte Markdown

    plain = markdown.to_s.gsub(LINK) { "#{Regexp.last_match(1)}: #{full(Regexp.last_match(2))}" }.gsub(/^\#{1,6}\s+/, '')
    plain.gsub(/\*\*(.+?)\*\*/m, @channel == 'WhatsApp' ? '*\1*' : '\1')
  end

  def buttons(choices, body)
    return unless buttons? && choices.any?

    count, letters, length = BUTTONS.fetch(@channel)
    items = items_for(choices, letters)
    items if items.size == choices.size && items.size <= count && body.length <= length
  end

  # Por párrafos; si uno solo no cabe, por renglones y al final por palabras.
  def split(text)
    parts = []
    while text.length > limit
      cut = CUTS.filter_map { |mark| text.rindex(mark, limit) }.find { |at| at > limit / 3 } || limit
      parts << text[0...cut].strip
      text = text[cut..].strip
    end
    parts << text
  end

  def self.base = ENV.fetch('FRONTEND_URL', '').chomp('/')

  private

  # Solo las que caben y no se repiten.
  def items_for(choices, letters)
    titles = choices.map { |choice| DaliChannels::Choices.short(choice) }.uniq
    titles.select { |title| fits?(title, letters) }.map { |title| { 'title' => title, 'value' => title } }
  end

  def fits?(title, letters) = title.length <= letters && title.bytesize <= VALUE_BYTES

  def full(url) = url.start_with?('/') ? "#{self.class.base}#{url}" : url

  def twilio? = @inbox.channel_type == 'Channel::TwilioSms'

  # UnoAPI y Twilio mandan solo el texto: los botones se perderían.
  def buttons? = BUTTONS.key?(@channel) && !twilio? && !(@channel == 'WhatsApp' && @inbox.channel.provider == 'unoapi')

  def limit = twilio? ? TWILIO_LIMIT : LIMITS.fetch(@channel)
end
