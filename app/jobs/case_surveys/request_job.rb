# frozen_string_literal: true

# Plan-Organizador-Sectores F1.5 — pide la calificación del caso que se acaba de resolver o cerrar (CaseSurvey).
class CaseSurveys::RequestJob < ApplicationJob
  queue_as :low

  def perform(ticket_id)
    ticket = CaseTicket.find_by(id: ticket_id)
    CaseSurvey.new(ticket).call if ticket
  end
end
