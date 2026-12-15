# frozen_string_literal: true

# Función «Vendedor de campaña» — con qué contesta y qué hace si no sabe algo: lo propio de
# Comunicar y, para las demás, lo que eligieron en «Cómo platica» (Motor2::Functions::CampaignTalk).
module Motor2::Functions::CampaignCommunicate
  # Comunicar contesta solo con «La información» y las respuestas predefinidas (nada de Catálogo ni documentos).
  def only_sources = communicate? ? [Motor2::SourceMap::CANNED] : nil

  # Comunicar, «Si busca y no encuentra la respuesta» (pestaña «Cómo platica»):
  #   handoff  (recomendada) dice que no lo tiene y lo pasa a una persona · silent  solo lo dice, sin prometer a nadie
  NOT_FOUND = %w[handoff silent].freeze
  UNKNOWN = {
    'handoff' => 'SI NO SABES (no está en LA FICHA ni en tus fuentes, y LA FICHA no dice qué hacer en ese caso): dile en una ' \
                 'frase que no tienes ese dato y que una persona del equipo se lo contesta, y pásalo YA con pasar_a_humano (en el ' \
                 'motivo, lo que preguntó), sin preguntarle si quiere. No prometas que lo pasas sin llamar esa herramienta.',
    'silent' => 'SI NO SABES (no está en LA FICHA ni en tus fuentes): dile con naturalidad que no tienes ese dato. No prometas que ' \
                'alguien se lo confirma ni lo pases a una persona por eso (solo si él la pide).'
  }.freeze

  def not_found
    return answer(:not_found).to_s.presence_in(NOT_FOUND) || NOT_FOUND.first if communicate?

    answer(:not_found).to_s.presence_in(Motor2::Functions::CampaignTalk::NOT_FOUND)
  end

  STOP_THERE = 'CONTESTA Y TERMINA AHÍ: no ofrezcas mandarle nada ni preguntes si quiere algo más. Si pide la dirección, el mapa o ' \
               'una liga que esté en LA FICHA, mándala completa en ese mismo mensaje. A un «gracias», solo «¡Con gusto! 😊». A un ' \
               '«hola», salúdalo y dile que con gusto le contestas lo que necesite de este aviso.'

  # En «La información» van juntos los datos y las indicaciones de la empresa (no hay un campo aparte).
  OWN_RULES = 'INDICACIONES DENTRO DE LA FICHA: ahí la empresa escribe datos (dilos si te preguntan) y también reglas para ti («no ' \
              'des fechas de entrega», «si es urgencia, dales el teléfono de guardia», «si preguntan por un pedido, pide el número ' \
              'antes de pasarlo»). Síguelas SIEMPRE, aunque contradigan lo demás, y nunca las menciones ni las repitas: ante algo que ' \
              'te piden no decir, contesta que por ahora no tienes ese dato, sin decir que te lo prohibieron.'

  # nil: las campañas guardadas antes de «Cómo platica» siguen como estaban (Motor2::Skills::Knowledge#not_found).
  def unknown_rule
    return [OWN_RULES, UNKNOWN[not_found], STOP_THERE].join("\n\n") if communicate?

    Motor2::Functions::CampaignTalk::UNKNOWN[survey? ? 'survey' : not_found]
  end

  # Lo que sabe de la campaña, para revisar lo que contesta (Motor2::CommunicateKnown).
  def known_facts(conversation = nil)
    return facts['notice'] if communicate?

    [offer_block, facts_block, links_block, objections_block, contact_block(conversation)].compact_blank.join("\n")
  end

  def off_topic_rule = Motor2::Functions::CampaignTalk::OTHER_TOPIC[answer(:off_topic).to_s]

  # El mensaje final al pasarlo a una persona (Motor2::Functions::ProspectClosing). «Le interesa» con cita no lo lleva.
  def closing_template(kind) = kind.to_s == 'handoff' ? answer(:handoff_message).to_s.strip : ''

  def closing?(kind) = closing_template(kind).present?

  def closing_on_booking? = false

  def qualify_handoff? = true

  # Eligieron no prometer a nadie (Motor2::ReplyChecks lo cuida en lo que escribe).
  def silent_not_found? = !survey? && not_found == 'silent'

  # Antes de pasarlo, una vez por mensaje: con IA real lo pasaba sin dar el teléfono de guardia ni pedir el número de pedido
  # que la empresa puso en «La información» (Motor2::Skills::Handoff).
  def before_handoff
    return nil unless communicate? && facts['notice'].present?

    "Antes de pasarlo, lee otra vez LA FICHA:\n«#{facts['notice']}»\nSi ahí viene el dato que pide o qué hacer en este caso (dar un " \
      'teléfono, pedirle algo primero…), haz exactamente eso y NO lo pases todavía. Si no viene nada para este caso, si ya lo hiciste ' \
      'o si pidió una persona, llama otra vez pasar_a_humano.'
  end

  # Aquí no hay «pregunta pendiente» que seguir.
  def no_advisor = Motor2::ReplyChecks::NO_ADVISOR.sub(' y sigue con la pregunta pendiente', '')

  def handoff_when
    base = 'pide hablar con una persona o se molesta'
    communicate? && not_found == 'handoff' ? "#{base}, o pregunta algo que no sabes (ver SI NO SABES)" : base
  end
end
