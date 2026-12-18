# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) — Invitar, confirmando en la plática: si va o no va al evento.
module Motor2::Skills::CampaignAttendance
  private

  def attendance(going, note)
    return { error: Motor2::CampaignIntent::NOT_GOING_YET } if going == true && !@turn.going?

    return not_going!(note) unless going == true

    error = mark(:confirmed)
    error ? { error: error } : confirmed!(note)
  end

  def not_going!(note)
    error = mark(:cancelled)
    return { error: error } if error

    trace.event(:evento, 'No va')
    not_now!(note.presence || 'No va')
  end

  def confirmed!(note)
    trace.event(:evento, 'Confirmó su asistencia')
    state['achieved'] = true
    @turn.decide('achieved', ['Confirmó su asistencia', note.presence].compact.join(': '))
    attach_rule('confirm') # mapa, agenda, boleto…
    fixed('achieved')
  end

  def mark(status) = test? ? nil : mark_attendee(status)

  # La información completa, confirmando en la plática: termina pidiéndole que confirme (si no lo pregunta ya).
  def asking_to_confirm(text)
    return text unless function.goal == 'confirm' && function.event && text.exclude?('?')

    "#{text.rstrip}\n\n#{Motor2::CampaignGoing::ASK_GOING[Motor2::Welcome.usted?(config.account) ? 1 : 0]}"
  end

  # Su lugar en el evento (Eventos): confirmó o canceló. Regresa el error, o nil.
  def mark_attendee(status)
    event = function.event
    return 'La campaña no tiene evento: pásalo con una persona.' unless event && contact

    Motor2::EventSeat.call(event, contact, status, campaign: @turn.tracking&.tracking_campaign)
    nil
  end
end
