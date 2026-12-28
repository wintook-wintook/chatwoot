# frozen_string_literal: true

# Motor 2.0 › «Plática» — lo que el código deduce de la plática y de la memoria (Motor2::Skills::Conversation):
# si ya saludó, qué horarios y ligas ya dio, cuántas veces pidió cada dato, de qué unidad se habla y en qué etapa va.
# Todo sale de la plática (sirve igual en «Probar» y en una conversación real) y de motor2_state.
module Motor2::Skills::ConversationFacts
  ASKS = { 'correo' => /correo|e-?mail|\bmail\b/i, 'empresa' => /empresa|negocio|compa[ñn][ií]a/i,
           'nombre' => /tu nombre|c[oó]mo te llamas|a nombre de qui[eé]n/i, 'ciudad' => /ciudad|de d[oó]nde/i }.freeze
  REFUSE = /\b(no\s+(lo\s+|la\s+)?tengo|no\s+cuento\s+con|no\s+uso|no\s+manejo|sin\s+correo|prefiero\s+no|no\s+quiero\s+dar(lo|la)?|
             no\s+te\s+(lo|la)\s+puedo\s+dar|no\s+tengo\s+empresa|soy\s+particular|es\s+para\s+m[ií])\b/xi
  ASKS_CITA = /\b(cita|agend|apart|horario|visit|veng[ao]n?|venir|cu[aá]ndo\s+(puedo|paso|voy)|ir\s+a\s+verl|a\s+las\s+\d)/i
  ASKS_LINK = /\b(liga|link|enlace|p[aá]gina)\b/i
  MAX_ASKS = 2

  private

  def facts_from(history)
    @history = Array(history)
    @assistant = @history.select { |m| m[:role].to_s == 'assistant' }.map { |m| m[:content].to_s }
    @customer = @history.reverse.find { |m| m[:role].to_s == 'user' }&.dig(:content).to_s
  end

  def greeted? = @assistant.any?

  # Los horarios que ya se le dieron y salieron en sus últimos mensajes.
  def slot_labels = Array(state['offered_slots']).filter_map { |s| s['texto'].presence }

  def slots_ever_shown? = slot_labels.any? { |label| @assistant.join("\n").include?(label) }

  def booking_url = config.skill('appointments').to_h['booking_url'].presence

  def link_ever_sent? = booking_url.present? && @assistant.any? { |text| text.include?(booking_url) }

  def asks_cita? = wants == 'cita' || @customer.match?(ASKS_CITA)

  def asks_link? = @customer.match?(ASKS_LINK)

  # Cuántas veces le preguntó cada dato (mensajes del agente con pregunta que lo mencionan).
  def asks_count(field) = @assistant.count { |text| text.include?('?') && text.match?(ASKS[field]) }

  # Dijo que no tiene (o no quiere dar) lo que se le acaba de pedir; o ya se le pidió MAX_ASKS veces.
  def refused_fields(missing)
    last_asked = @assistant.last.to_s
    said_no = missing.select { |f| last_asked.match?(ASKS[f]) } if @customer.match?(REFUSE)
    tired = missing.select { |f| asks_count(f) >= MAX_ASKS }
    (Array(understood['no_tiene']) & missing) | Array(said_no) | tired
  end

  # La unidad de la que habla: la que dijo («el 2») o la última que se le ofreció.
  def focus_unit
    offered = Array(state['unidades'])
    return if wants == 'foto' && offered.many? && !points_to_one?(offered)

    row = understood['sobre'] ? offered[understood['sobre'] - 1] : offered.last
    row && InventoryUnit.find_by(id: row['id'], account_id: config.account.id)
  end

  # 2026-12-24: «¿me pasas fotos?» después de una lista es en general, no de la última que se le mostró (mostrarla no es que
  # le interese): solo si señala una («esa», «la 2», «la primera») o la nombra por lo que la distingue de las otras.
  POINTS = /\b(es[eao]|est[eao]|aquel(la)?|primer[oa]?|segund[oa]|tercer[oa]?|[uú]ltim[oa]|(la|el|n[uú]mero)\s+\d+|(la|el)\s+de)\b/i

  def points_to_one?(offered)
    return true if @customer.match?(POINTS)

    titles = offered.map { |o| UnitSales::AgentSearch.plain(o['titulo']).split.uniq }
    said = UnitSales::AgentSearch.plain(@customer).split
    titles.flatten.tally.any? { |word, times| word.size >= 3 && times < titles.size && said.include?(word) }
  end

  def focus_number
    offered = Array(state['unidades'])
    understood['sobre'] || (offered.size if offered.any?)
  end

  # Hay opciones que enseñar antes de la cita: inventario, o catálogo cuando la cita no es de servicios (en una cita de
  # servicios, el servicio ya es la opción).
  def option_sources? = config.skill_on?('units') || (config.skill_on?('recommend') && !config.skill('appointments').to_h['services'])

  def options_shown? = Array(state['unidades']).any? || Array(state['recomendados']).any? || memory_flag('opciones')

  def need_known? = memory_flag('busca').present? || options_shown?

  def memory_flag(key) = state['platica'].to_h[key]

  def remember!(key, value)
    state['platica'] = state['platica'].to_h.merge(key => value)
  end

  def closed? = Array(state['appointments']).reject { |a| a['cancelled'] }.any? || @turn.decision.present?

  # entender → opciones → dudas → cerrar (→ cerrado). Los horarios no se abren antes de entender qué busca.
  def stage
    return 'cerrado' if closed?
    return 'cerrar' if slots_ever_shown?
    return 'entender' unless need_known?
    return 'opciones' if option_sources? && !options_shown?

    'dudas'
  end
end
