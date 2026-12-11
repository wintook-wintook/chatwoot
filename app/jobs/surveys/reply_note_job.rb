# frozen_string_literal: true

# Plan-Encuestas — el cliente escribió: si tiene una encuesta reciente y ningún agente lo atiende, nota para la persona
# (Surveys::ReplyNote). Un minuto después, para que el agente de la bandeja alcance a tomar la conversación.
class Surveys::ReplyNoteJob < ApplicationJob
  queue_as :low
  DELAY = 1.minute

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Surveys::ReplyNote.call(message) if message
  end
end
