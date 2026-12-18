# frozen_string_literal: true

# Función «Vendedor de campaña» — «Cómo platica» en todas las campañas (2026-12-14), como en los Agentes listos:
#   not_found        si busca y no encuentra la respuesta. Ofrecer, Invitar, Reactivar y Recordar:
#                      advisor  (recomendada) dice que una persona se lo confirma y sigue; queda una nota para el equipo
#                      silent   solo lo dice y sigue, sin prometer a nadie
#                    Comunicar tiene las suyas (CampaignCommunicate); en Encuesta siempre lo dice y sigue con la pregunta.
#   off_topic        si escribe algo que no tiene que ver: redirect (recomendada) lo regresa con amabilidad · answer en 1 o 2
#                    líneas, sin buscar
#   handoff_message  el mensaje final al pasarlo a una persona, tal cual (Motor2::Functions::ProspectClosing); vacío: la IA se
#                    despide. No sale cuando lo recibe otro agente de IA (Motor2::Relay): ese sigue la plática.
# Las campañas guardadas sin esto siguen como estaban.
module Motor2::Functions::CampaignTalk
  SALES = %w[offer appointments invite reactivate renew].freeze
  NOT_FOUND = %w[advisor silent].freeze
  OFF_TOPIC = %w[redirect answer].freeze
  MAX_MESSAGE = 500
  # Lo de la campaña que el agente recibe tal cual (TrackingCampaigns::Motor2Brief.seller_answers).
  SAME_KEYS = %w[lead after_booking winback offer_what offer_goal goal_keyword labels event_id survey_questions low_score valid_until
                 survey_items low_case not_found off_topic handoff_message].freeze

  UNKNOWN = {
    'advisor' => 'SI NO SABES (no está en LA FICHA ni en tus fuentes): dile que no tienes ese dato a la mano y que una persona del equipo ' \
                 'se lo confirma, y sigue con la campaña. No lo pases a una persona solo por eso (solo si él la pide).',
    'silent' => 'SI NO SABES (no está en LA FICHA ni en tus fuentes): dile con naturalidad que no tienes ese dato y sigue con la ' \
                'campaña. No prometas que alguien se lo confirma ni lo pases a una persona por eso (solo si él la pide).',
    'survey' => 'SI NO SABES algo que pregunta (no está en LA FICHA): dile en corto que no tienes ese dato y, en el mismo mensaje, sigue ' \
                'con la pregunta pendiente. No prometas que alguien se lo confirma.'
  }.freeze

  OTHER_TOPIC = {
    'redirect' => 'SI ESCRIBE ALGO QUE NO TIENE QUE VER con la empresa ni con la campaña (chistes, tareas, noticias, otro negocio): no ' \
                  'lo contestes ni lo busques; dile con amabilidad que por aquí solo puedes ayudarle con lo de la empresa (nunca le ' \
                  'digas «campaña») y sigue. Eso no es «no saber»: no lo pases a una persona ni digas que alguien se lo confirma.',
    'answer' => 'SI ESCRIBE ALGO QUE NO TIENE QUE VER con la empresa ni con la campaña: contéstale con amabilidad en 1 o 2 líneas, sin ' \
                'buscar ni inventar datos, y sigue. Eso no es «no saber»: no lo pases a una persona ni digas que alguien se lo confirma.'
  }.freeze

  module_function

  # Lo que guarda la campaña (TrackingCampaigns::Motor2Brief). not_found de Comunicar lo guarda CommunicateRepeats.
  def brief(raw)
    { 'not_found' => (raw['not_found'].to_s.presence_in(NOT_FOUND) if SALES.include?(raw['kind'].to_s)),
      'off_topic' => raw['off_topic'].to_s.presence_in(OFF_TOPIC),
      'handoff_message' => raw['handoff_message'].to_s.strip.first(MAX_MESSAGE).presence }.compact
  end

  # «Le interesa» que recibe una persona cierra igual que pasarlo: lleva el mismo mensaje final.
  def closing_decision(function, decision, tracking)
    return decision unless decision&.first.to_s == 'relay' && function.respond_to?(:relay_to_person?)

    person = tracking ? Motor2::Relay.target_for(tracking, function)&.dig(:person) : function.relay_to_person?
    person ? ['handoff', decision.last] : decision
  end
end
