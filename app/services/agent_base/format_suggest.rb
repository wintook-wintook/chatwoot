# frozen_string_literal: true

# «Armarlo con Dali» (2026-12-09) — lee las «Indicaciones del formato» con sus palabras y acomoda los combos de
# AgentBase::MessageFormat (emojis, firma, separación, negritas). Lo que no cabe en un combo se queda en notes (va a la
# IA de los agentes). Si le pasan la bienvenida, avisa si tiene algo raro (signos de más, espacios). No guarda nada.
#
#   AgentBase::FormatSuggest.new(account, 'separado, sin tantos emojis', welcome: '¿hola…').call
#   → { format: { 'emojis' => 'one', …, 'notes' => '…' }, tips: ['Tu bienvenida…'] } o nil si no hay IA
#   Solo cambia los combos de los que habló; los demás se quedan como estaban (current) o con los de omisión.
class AgentBase::FormatSuggest < Cases::Ai::BaseService
  SYSTEM = <<~TEXT
    Acomodas cómo se ven los mensajes que los agentes de IA de una empresa le mandan a sus clientes por WhatsApp. Lees
    lo que pidió la empresa con sus palabras. Para cada combo, elige una opción SOLO si la empresa habló de eso; si no
    dijo nada de ese tema, pon "igual". Contesta SOLO JSON:
    { "emojis": "igual|one|none|free", "signature": "igual|first|always|never", "spacing": "igual|airy|compact",
      "bold": "igual|key|never",
      "notes": "SOLO de LO QUE PIDIÓ LA EMPRESA (nunca de las bienvenidas): lo que NINGÚN combo cubre (p. ej. «siempre con el nombre del cliente», «sin abreviaturas»); si
                todo cupo en los combos, cadena vacía. No repitas lo que ya quedó en un combo.",
      "tips": ["solo problemas CONCRETOS de sus mensajes de bienvenida: di de qué agente es y propón cómo quedaría
               corregido, en una sola sugerencia por bienvenida; si no hay problemas, []. Nada de consejos generales."] }
    Qué significa cada opción:
    - emojis (habló de emojis o caritas): one = uno como máximo; none = sin emojis; free = libres.
    - signature (habló de firmar o despedirse): first = solo en el primer mensaje y al despedirse; always = en todos; never = nunca.
    - spacing (habló de separar, espacios, que se vea claro o todo junto): airy = párrafos cortos con un renglón en blanco
      entre ideas; compact = todo junto.
    - bold (habló de negritas o resaltar): key = solo el dato clave (fecha, folio, monto); never = sin negritas.
  TEXT

  # current: los combos como están en la pantalla (lo que no mencionó se queda así).
  def initialize(account, notes, welcome: '', current: nil)
    super(account: account)
    @current = AgentBase::MessageFormat.clean(current || {})
    @notes = notes.to_s.strip.first(AgentBase::MessageFormat::MAX_NOTES)
    @welcome = welcome.to_s.strip.first(500).presence || agent_welcomes
  end

  def call
    user = "LO QUE PIDIÓ LA EMPRESA:\n#{@notes.presence || '(nada)'}"
    user += "\n\nSUS MENSAJES DE BIENVENIDA (revísalos: signos de más, espacios, mayúsculas):\n#{@welcome}" if @welcome.present?
    data = chat(system: SYSTEM, user: user, json: true, temperature: 0.1, max_tokens: 400)
    return nil unless data.is_a?(Hash)

    said = data.slice(*AgentBase::MessageFormat::OPTIONS.keys).reject { |_k, v| v.to_s == 'igual' }
    { format: AgentBase::MessageFormat.clean(@current.merge(said).merge('notes' => data['notes'].to_s)), tips: Array(data['tips']).map do |t|
                                                                                                                 t.to_s.strip.first(200)
                                                                                                               end.compact_blank.first(3) }
  end

  private

  # Sin bienvenida en la petición: las de sus agentes listos (para avisarle si alguna tiene algo raro).
  def agent_welcomes
    TrackingTemplate.where(account_id: @account.id, archived_at: nil, agent_function: Motor2::Functions::CLASSES.keys)
                    .order(updated_at: :desc).limit(20)
                    .filter_map { |t| "Bienvenida del agente «#{t.name}»: #{t.motor2.to_h['welcome']}" if t.motor2.to_h['welcome'].present? }
                    .first(3).join("\n")
  end

  def model = AiModels::REVIEW
end
