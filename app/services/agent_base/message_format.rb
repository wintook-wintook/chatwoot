# frozen_string_literal: true

# Formato de los mensajes (2026-12-09) — base común de Seguimiento IA y Agentes listos (NO Agentes a medida).
# Ajustes › Tu empresa › «Cómo habla tu empresa» › «Formato de los mensajes». Si la empresa no lo llenó, va DEFAULTS.
# Vive en account.custom_attributes['ai_format'].
#
#   emojis     none | one (por omisión) | free
#   signature  first (por omisión: primer mensaje y al despedirse o pasarlo) | always | never
#   spacing    airy (por omisión: un renglón en blanco entre ideas) | compact
#   bold       key (por omisión: solo el dato clave) | never
#   notes      «Indicaciones del formato» con sus palabras (lo que no cabe en un combo va a la IA)
#
#   AgentBase::MessageFormat.get(account)                          → los valores (con los de omisión)
#   AgentBase::MessageFormat.prompt_block(format)                  → las reglas para la IA
#   AgentBase::MessageFormat.apply(text, format:, channel:, …)     → el texto ya acomodado (código, sin IA)
module AgentBase::MessageFormat
  KEY = 'ai_format'
  OPTIONS = { 'emojis' => %w[one none free], 'signature' => %w[first always never], 'spacing' => %w[airy compact],
              'bold' => %w[key never] }.freeze
  DEFAULTS = OPTIONS.transform_values(&:first).merge('notes' => '').freeze
  MAX_NOTES = 600
  # Canales que no muestran negritas ni ligas con formato (se manda el texto limpio).
  PLAIN = %w[Channel::FacebookPage Channel::Instagram Channel::Sms Channel::TwilioSms Channel::Line].freeze
  WHATSAPP = %w[Channel::Whatsapp Channel::Unoapi].freeze
  EMOJI = /\p{Extended_Pictographic}(?:️|‍\p{Extended_Pictographic}|[\u{1F3FB}-\u{1F3FF}])*/
  SENTENCE_END = /(?<=[.!?…])\s+(?=[¿¡"«(]?[[:upper:]¿¡])/

  module_function

  def get(account) = clean(account.custom_attributes.to_h[KEY].to_h)

  def clean(attrs)
    attrs = attrs.to_h.stringify_keys
    OPTIONS.to_h { |key, list| [key, attrs[key].to_s.presence_in(list) || DEFAULTS[key]] }
           .merge('notes' => attrs['notes'].to_s.strip.first(MAX_NOTES))
  end

  def update!(account, attrs)
    account.custom_attributes = account.custom_attributes.to_h.merge(KEY => clean(attrs))
    account.save!
    get(account)
  end

  RULES = {
    'emojis' => { 'none' => 'Sin emojis.', 'one' => 'Un emoji como máximo por mensaje (o ninguno).', 'free' => 'Emojis con moderación.' },
    'signature' => { 'first' => 'La firma de la empresa solo en tu primer mensaje y al despedirte o pasarlo a una persona; ' \
                                'no en cada mensaje.',
                     'always' => 'Cierra cada mensaje con la firma de la empresa.', 'never' => 'No firmes los mensajes.' },
    'spacing' => { 'airy' => 'Párrafos cortos (1 o 2 oraciones) separados por un renglón en blanco; la pregunta va sola al final.',
                   'compact' => 'Un solo párrafo corto; la pregunta al final.' },
    'bold' => { 'key' => 'Negritas solo para el dato clave (día y hora de la cita, folio, monto), con *un asterisco*; ' \
                         'nada de títulos ni ##.',
                'never' => 'Sin negritas, títulos ni otro formato.' }
  }.freeze

  def prompt_block(format)
    lines = OPTIONS.keys.map { |key| "- #{RULES[key][format[key]]}" }
    lines << '- Si das 3 o más opciones (horarios, productos, pasos), una por renglón empezando con «• ».'
    lines << '- Las ligas tal cual (https://…), sin [texto](liga).'
    lines << "- Lo que pidió la empresa: #{format['notes']}" if format['notes'].present?
    "FORMATO DE TUS MENSAJES:\n#{lines.join("\n")}"
  end

  # El texto que se manda, acomodado. signature: la firma de «Cómo habla tu empresa» (para quitarla donde no va);
  # turn: { first: es el primer mensaje de la plática, closing: se despide o lo pasa } (sin turn, la firma se queda).
  def apply(text, format:, channel: nil, signature: nil, turn: {})
    return text.to_s if text.blank?

    out = markup(text.to_s, channel, format['bold'])
    out = emojis(out, format['emojis'])
    out = without_signature(out, signature) if drop_signature?(format['signature'], turn.fetch(:first, true), turn.fetch(:closing, true))
    out = paragraphs(out) if format['spacing'] == 'airy'
    spaces(out)
  end

  # Negritas y ligas según el canal: WhatsApp usa *x*; los que no muestran formato, el texto limpio.
  def markup(text, channel, bold)
    out = links(text.gsub(/^\s{0,3}#+\s*/, '').gsub(/^[ \t]*[-*][ \t]+/, '• '))
    out = out.gsub(/\*\*([^*\n]+)\*\*/, '*\1*').gsub(/__([^_\n]+)__/, '_\1_')
    return out unless bold == 'never' || PLAIN.include?(channel.to_s)

    out.gsub(/(?<![\w*])\*([^*\n]+)\*(?![\w*])/, '\1')
  end

  # [texto](https://…) → «texto: https://…» (o solo la liga si el texto es la liga).
  def links(text)
    text.gsub(/\[([^\]]+)\]\((https?:[^)\s]+)\)/) do
      label = Regexp.last_match(1)
      url = Regexp.last_match(2)
      label == url ? url : "#{label}: #{url}"
    end
  end

  def emojis(text, mode)
    return text if mode == 'free'
    return text.gsub(EMOJI, '').gsub(/[ \t]+$/, '') if mode == 'none'

    seen = false
    text.gsub(EMOJI) { |e| seen ? '' : (seen = true) && e }
  end

  def drop_signature?(mode, first, closing) = mode == 'never' || (mode == 'first' && !first && !closing)

  # La firma al final (sola en su renglón o pegada al último): se quita.
  def without_signature(text, signature)
    sig = signature.to_s.strip.sub(/\A[—–-]+\s*/, '')
    return text if sig.blank?

    text.sub(/[\s—–-]*#{Regexp.escape(sig)}[.!\s]*\z/i, '')
  end

  # Un mensaje largo en un solo párrafo (más de LONG caracteres): párrafos cortos y la pregunta final aparte.
  # Si ya trae renglones (una lista, la firma) se respeta; los cortos se quedan juntos.
  LONG = 160

  def paragraphs(text)
    text = text.strip
    return text if text.include?("\n") || text.length <= LONG

    body, question = split_question(text)
    [*blocks(body.split(SENTENCE_END)), question].compact_blank.join("\n\n")
  end

  # Oraciones juntas mientras el párrafo no pase de LONG caracteres.
  def blocks(sentences)
    sentences.each_with_object([]) do |sentence, list|
      if list.any? && (list.last.length + sentence.length) < LONG
        list[-1] = "#{list.last} #{sentence}"
      else
        list << sentence
      end
    end
  end

  # La última pregunta («¿…?» al final), aparte del resto.
  def split_question(text)
    match = text.match(/\s*(¿[^¿]*\?)\s*\z/)
    return [text, nil] unless match&.begin(0)&.positive?

    [text[0...match.begin(0)], match[1]]
  end

  # Sin espacios dobles ni antes de la puntuación, sin espacios al inicio o fin de renglón y a lo más un renglón vacío.
  def spaces(text)
    text.gsub(/[ \t]+/, ' ').gsub(/ +([?!.,;:])(?=\s|\z)/, '\1').gsub(/([¿¡]) +/, '\1')
        .split("\n").map(&:strip).join("\n").gsub(/\n{3,}/, "\n\n").strip
  end
end
