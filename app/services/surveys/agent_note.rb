# frozen_string_literal: true

# Plan-Encuestas — lo que el agente de IA sabe de la opinión del cliente: su última encuesta (de los últimos 6 meses),
# con su calificación y comentario, para tratarlo con cuidado si calificó bajo o agradecerle si es promotor. Solo con el
# módulo Encuestas prendido (sin él, el agente queda igual que siempre).
#
#   Surveys::AgentNote.block(contact) → "OPINIÓN DEL CLIENTE: …" o nil
module Surveys::AgentNote
  WINDOW = 180.days
  CARE = {
    'detractor' => 'calificó bajo: trátalo con cuidado, sin mencionar la encuesta, y si trae un problema resuélvelo o pásalo pronto',
    'bad' => 'calificó bajo: trátalo con cuidado, sin mencionar la encuesta, y si trae un problema resuélvelo o pásalo pronto',
    'promoter' => 'es promotor: le gustó el servicio', 'good' => 'quedó contento con el servicio'
  }.freeze

  module_function

  def block(contact)
    return unless contact&.account&.capability?(:surveys)

    last = SurveyResponse.where(account_id: contact.account_id, contact_id: contact.id, answered_at: WINDOW.ago..).order(:answered_at).last
    last && "OPINIÓN DEL CLIENTE: #{parts(last).compact.join(' · ')}."
  rescue StandardError => e
    Rails.logger.warn("[Surveys::AgentNote] #{e.message}")
    nil
  end

  def parts(last)
    score = last.nps ? "NPS #{last.nps} de 10" : (last.csat && "#{last.csat.to_f} de 5")
    comment = %(comentó: "#{last.comment.first(200)}") if last.comment
    ["#{last.title} (#{last.answered_at.to_date})", score, CARE[last.band], comment]
  end
end
