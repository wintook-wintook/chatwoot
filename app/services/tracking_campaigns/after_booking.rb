# frozen_string_literal: true

# Campañas con cita (Vender productos, Generar citas) — después de agendar, ¿quién sigue la conversación? (2026-12-15).
# Antes se le asignaba en silencio a quien atiende la cita, la IA se retiraba y nadie lo decía. Ahora:
#   brief['after_booking'] = { 'to' => 'host' | 'person', 'user_id', 'team_id' }
#     host    quien atiende la cita (de inicio; si la conversación ya tenía responsable, se queda con él)
#     person  la persona o equipo elegidos
# Al agendar cuenta como pasarlo a una persona: queda asignada, esperando a esa persona (Motor2::AttendClock, para el
# escalamiento de la bandeja) y con nota. La IA le dice al cliente quién lo atiende desde ahí
# (Motor2::Functions::CampaignSeller#offer_block). Lo usa Motor2::Functions::CampaignSellerOutcomes#booked.
module TrackingCampaigns::AfterBooking
  TO = %w[host person].freeze
  # Sin cita, para que la IA no hable de agendar al pasarlo (Motor2::Functions::CampaignSeller#after_booking_line).
  NO_BOOKING = '- Esta campaña NO agenda citas: al pasarlo, ofrécele que alguien del equipo lo atienda; no le hables de agendar.'

  module_function

  def sanitize(raw)
    raw = raw.is_a?(Hash) ? raw.stringify_keys : {}
    to = raw['to'].to_s.presence_in(TO) || 'host'
    return { 'to' => 'host' } if to == 'host'

    { 'to' => 'person', 'user_id' => raw['user_id'].presence&.to_i, 'team_id' => raw['team_id'].presence&.to_i }.compact
  end

  def person?(value) = value.to_h['to'] == 'person' && (value.to_h['user_id'].present? || value.to_h['team_id'].present?)

  # A quién se le entrega al agendar.
  def target(value, meeting, conversation)
    return { user_id: value['user_id'], team_id: value['team_id'] } if person?(value)

    conversation&.assignee_id.present? ? {} : { user_id: meeting.organizer_id }
  end

  # Para la IA y la nota: «Ana López», «el equipo Ventas» o «la persona que lo atiende en la cita».
  def who(value, account)
    return 'la persona que lo atiende en la cita' unless person?(value)

    user_name(account, value['user_id']) || team_name(account, value['team_id']) || 'una persona del equipo'
  end

  def user_name(account, id) = id && account.users.find_by(id: id)&.name

  def team_name(account, id) = id && account.teams.find_by(id: id)&.name&.then { |name| "el equipo #{name}" }

  # La línea para LA CAMPAÑA: con cita, quién lo atiende después; sin cita y «pasarlo», que no hable de agendar.
  def line(value, account, appointment, goal)
    return prompt_line(value, account) if appointment

    NO_BOOKING if goal == 'relay'
  end

  # Para la IA (LA CAMPAÑA): que el cliente sepa quién lo atiende después.
  def prompt_line(value, account)
    "- Después de agendar la cita, la plática sigue con #{who(value.to_h, account)}: al confirmarle la cita, dile que " \
      'cualquier cambio o duda se lo atiende por aquí.'
  end
end
