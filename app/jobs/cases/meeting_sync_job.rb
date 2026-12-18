# frozen_string_literal: true

# ================================================================================
# @tickets_cases F3 — Espejo de una reunión en Google Calendar (plan §4.4)
# ================================================================================
# Corre FUERA del request para que agendar no dependa de la latencia de Google:
# la reunión ya está guardada en MGCI cuando este job arranca. Si Google falla,
# `GoogleMirrorService` deja la fila en `failed` con el error a la vista y el
# agente puede reintentar desde la fila ("Reintentar"), así que no reintentamos
# en bucle contra la cuota de la API.
#
# `changes` viaja para que el servicio derive el `sendUpdates` del diff (§10.2b):
# mover la fecha o cambiar invitados escribe al cliente; corregir un typo no.
# ================================================================================

class Cases::MeetingSyncJob < ApplicationJob
  queue_as :low

  # Un agente de IA agenda dentro de la transacción de su turno (Motor2::Reply#with_lock): el job puede correr antes de
  # que la reunión quede guardada. Entonces se espera un poco y se intenta otra vez (si no, no había evento en Google).
  WAIT_FOR_COMMIT = 10.seconds
  MAX_WAITS = 6

  def perform(meeting_id, operation = 'create', changes = nil)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return wait_for_commit if meeting.nil?

    mirror = Cases::Meetings::GoogleMirrorService.new(meeting)

    case operation.to_s
    when 'create'
      mirror.create
      Booking::VideoLink.sent_later(meeting.reload) # la liga que no estuvo lista al agendar
    when 'update' then mirror.update(changes: changes)
    when 'cancel' then mirror.cancel
    end
    # Agenda (2026-12-07) — quien mira su calendario en «Compañeros» ve el cambio sin esperar los 2 min.
    AgendaItems::CoworkerCache.clear(meeting)
  rescue StandardError => e
    # El servicio ya captura los errores de la API; esto es la última red para
    # que un fallo del espejo nunca tumbe nada más.
    Rails.logger.error("[GestorTickets] MeetingSyncJob #{meeting_id}: #{e.message}")
  end

  private

  def wait_for_commit
    retry_job(wait: WAIT_FOR_COMMIT) if executions < MAX_WAITS
  end
end
