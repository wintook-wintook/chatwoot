# frozen_string_literal: true

# Motor 2.0 de Agentes a medida — docs/vault-tickets/implementacion/Plan-Motor-Agentes.md §11.
#
# Comparte las tablas del 1.0 (tracking_templates / contact_trackings) y se prende por agente:
# tracking_templates.engine = '2'. El modelo decide la plática; el código pone las reglas con
# habilidades (Motor2::Skills). El motor 1.0 (ContactTrackingResponseAnalyzerJob, RouterService)
# no se toca: solo hay dos desvíos, en Message#analyze_for_active_trackings (respuestas) y en
# ContactTrackingJob#generate_ai_message (intentos, con Motor2::AttemptHook sin editar el job).
module Motor2
  ENGINE = '2'
  # El cliente suele mandar varios mensajes seguidos: se espera y se contesta solo el último. Cada agente lo puede
  # cambiar («Esperar antes de contestar», answers['reply_wait'] en segundos: Functions::Extras::REPLY_WAITS).
  WAIT = 15.seconds
  # Los seguimientos que contestan. Pausado = lo atiende una persona.
  LIVE = %w[pending scheduled active].freeze

  module_function

  def on?(template)
    template.present? && template.engine.to_s == ENGINE
  end

  # El seguimiento 2.0 vivo de la conversación del mensaje (el más reciente), si lo hay.
  def tracking_for(message)
    return if message.conversation_id.blank?

    # También el que terminó sus recordatorios sin respuesta (Motor2::FollowUp): si contesta, lo retoma.
    ContactTracking.joins(:tracking_template)
                   .where(conversation_id: message.conversation_id)
                   .where("contact_trackings.status IN (:live) OR (contact_trackings.status = 'completed' AND " \
                          "contact_trackings.motor2_state ->> 'follow_up' = 'true') OR (#{Motor2::AfterGoal::SQL})", live: LIVE + %w[paused])
                   .where(tracking_templates: { engine: ENGINE })
                   .order(created_at: :desc).first
  end

  # Cuánto esperar antes de contestar este mensaje: lo que eligió su agente (o 15 s).
  def wait_for(message)
    template = tracking_for(message)&.tracking_template || Motor2::InboxRouter.agent_for(message)
    seconds = template&.motor2.to_h.dig('answers', 'reply_wait').to_i
    Motor2::Functions::Extras::REPLY_WAITS.include?(seconds) ? seconds.seconds : WAIT
  rescue StandardError
    WAIT
  end

  # Para el desvío de Message: el mensaje es del cliente y lo atiende un agente 2.0, ya sea
  # porque la conversación tiene su seguimiento o porque el agente atiende esa bandeja
  # (Motor2::InboxRouter).
  def takes?(message)
    message.incoming? && (tracking_for(message).present? || Motor2::InboxRouter.takes?(message))
  end
end
