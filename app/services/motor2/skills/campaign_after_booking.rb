# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) con cita — al agendar, el cliente sabe quién lo atiende después (2026-12-15).
# La instrucción en LA CAMPAÑA no bastaba (con IA real confirmaba la cita y no lo decía): si en este turno agendó y la
# respuesta no nombra a quien sigue, el código agrega «Cualquier cambio o duda, te atiende … por aquí.»
# Quién: el de «Después de agendar» (TrackingCampaigns::AfterBooking) o quien atiende la cita.
module Motor2::Skills::CampaignAfterBooking
  # Ya dijo quién lo atiende después («cualquier cambio…», «te atiende … por aquí»).
  ALREADY_SAID = /cualquier\s+(?:cambio|duda)|te\s+atiende|por\s+aqu[ií]\s+te/i

  def polish(reply)
    who = booked_now? && after_booking_who
    return super unless who && !reply.to_s.match?(ALREADY_SAID)

    line = "Cualquier cambio o duda, te atiende #{who} por aquí."
    question = reply.to_s[/¿[^¿?]*\?\s*\z/]
    body = question ? reply.to_s.delete_suffix(question).strip : reply.to_s.strip
    super([body, line, question].compact_blank.join("\n\n"))
  end

  private

  def booked_now? = trace.tools.any? { |t| t['name'] == 'agendar_cita' && t['ok'] } && Array(state['appointments']).any?

  def after_booking_who
    after = function.answer(:after_booking).to_h
    return TrackingCampaigns::AfterBooking.who(after, config.account) if TrackingCampaigns::AfterBooking.person?(after)

    entry = Array(state['appointments']).last.to_h
    entry['with'].presence || CaseMeeting.find_by(id: entry['meeting_id'])&.organizer&.name
  end
end
