# frozen_string_literal: true

# Base común de los agentes que le hablan a clientes (Seguimiento IA y Agentes listos; NO los
# Agentes a medida, que son otro motor): «Cómo habla tu empresa». Lo llena el administrador una
# vez y todos lo toman. Lo particular de cada agente o seguimiento manda sobre esto.
#
#   AgentBase::CompanyVoice.get(account)            → { 'who' => …, 'tone' => …, … }
#   AgentBase::CompanyVoice.update!(account, attrs)  → guarda (vacío = no se usa)
#   AgentBase::CompanyVoice.block(account, draft)    → el bloque para el prompt ('' si no hay nada)
#   AgentBase::CompanyVoice.for_agent(account, own)  → lo de la empresa con lo que un agente listo cambió solo para él
#   AgentBase::CompanyVoice.clean(attrs)             → solo los campos que existen, con tope
#
# Vive en account.custom_attributes['ai_voice'].
#
# Tono (2026-12-09): uno de TONES (cercano | formal | directo); lo fino del estilo va en «Detalle del estilo».
# Antes era texto libre: al leerlo, «de usted»/«formal» → formal, «directo» → directo, lo demás → cercano, y el
# texto pasa al detalle (si estaba vacío). Los agentes listos parten de este tono (Motor2::Config#tone_key).
module AgentBase::CompanyVoice
  FIELDS = {
    'who' => 'Quiénes somos',
    'tone' => 'Tono',
    'style' => 'Detalle del estilo',
    'signature' => 'Cómo firmar o despedirse',
    'roles' => 'Quién es quién (contactos que no son clientes y cómo tratarlos)',
    'after_hours' => 'Fuera de horario, qué decir',
    'never' => 'Nunca',
    'words' => 'Palabras propias o a evitar'
  }.freeze
  TONES = { 'cercano' => { form: 'tu', text: 'cercano y amable, de tú' },
            'formal' => { form: 'usted', text: 'formal y respetuoso, de usted' },
            'directo' => { form: 'tu', text: 'directo y práctico, de tú' } }.freeze
  DEFAULT_TONE = 'cercano'
  MAX_CHARS = 600
  KEY = 'ai_voice'

  module_function

  def get(account)
    saved = account.custom_attributes.to_h[KEY].to_h
    upgrade(FIELDS.keys.index_with { |key| saved[key].to_s })
  end

  def clean(attrs)
    upgrade(FIELDS.keys.index_with { |key| attrs.to_h.stringify_keys[key].to_s.strip.first(MAX_CHARS) }).compact_blank
  end

  # El tono de antes (texto libre) a una de las opciones; el texto, al detalle del estilo.
  def upgrade(values)
    tone = values['tone'].to_s.strip
    return values if tone.blank? || TONES.key?(tone)

    values.merge('tone' => tone_key(tone), 'style' => values['style'].presence || tone)
  end

  def tone_key(text)
    return 'formal' if text.match?(/\busted\b|formal/i)

    text.match?(/directo/i) ? 'directo' : DEFAULT_TONE
  end

  # 'tu' | 'usted' del tono (Motor2::Prompt::TONES).
  def tone_form(key) = TONES.dig(key, :form) || 'tu'

  # Cómo se escribe cada campo para la IA: el tono, en palabras.
  def describe(key, value) = key == 'tone' ? TONES.dig(value, :text) || value.to_s : value.to_s

  # Agentes listos (motor 2.0): lo que el agente cambió «solo para este agente» gana sobre lo de la empresa.
  def for_agent(account, own) = get(account).merge(clean(own))

  def update!(account, attrs)
    clean = clean(attrs)
    account.custom_attributes = account.custom_attributes.to_h.merge(KEY => clean)
    account.save!
    get(account)
  end

  # `draft`: lo que está en el formulario sin guardar (para «Probar»).
  # strong: los agentes listos (motor 2.0) lo siguen siempre (ya trae lo que el agente cambió para él).
  def block(account, draft = nil, strong: false)
    values = draft ? upgrade(draft.to_h.stringify_keys) : get(account)
    lines = FIELDS.filter_map { |key, label| "- #{label}: #{describe(key, values[key]).strip.first(MAX_CHARS)}" if values[key].present? }
    return '' if lines.empty?

    head = if strong
             'ASÍ HABLA LA EMPRESA (síguelo SIEMPRE en cada mensaje: tono, palabras, firma y lo que nunca se dice; ' \
               'manda sobre el estilo general de arriba):'
           else
             'CÓMO HABLA LA EMPRESA (general para todos sus agentes; lo particular de este agente o seguimiento manda):'
           end
    "#{head}\n#{lines.join("\n")}"
  end
end
