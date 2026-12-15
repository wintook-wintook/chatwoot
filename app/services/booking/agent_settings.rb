# frozen_string_literal: true

# Plan-Agenda-Citas — el agente con un tipo de cita (motor2['booking']['appointment_type_id'], «Agenda citas» en su
# ficha): quién atiende, cuánto dura, la modalidad, el lugar y si el cliente elige con quién salen del tipo, no de los
# campos del agente. Sin tipo (o con el tipo desactivado), el agente queda exactamente como estaba.
# offer (2026-12-09): cómo le ofrece la cita — slots (horarios en el chat, como siempre), link (la liga de la página de
# reservas) o both. La liga solo si el tipo es público; si no, horarios (booking_url vacío).
#
#   Booking::AgentSettings.apply(motor2_data, settings, account) → settings (los de siempre o con los del tipo)
module Booking::AgentSettings
  KINDS = { 'in_person' => 'oficina', 'call' => 'llamada', 'video' => 'videollamada', 'on_site' => 'visita' }.freeze
  OFFERS = %w[slots link both].freeze

  module_function

  def apply(data, settings, account)
    type = type_for(data, account)
    return settings unless type

    settings.merge('user_ids' => type.host_ids, 'minutes' => type.minutes, 'kind' => KINDS[type.modality], 'label' => type.name,
                   'location' => type.location.to_s, 'services' => type.duration_mode == 'services' || settings['services'] == true,
                   'choose_host' => type.customer_chooses, 'appointment_type_id' => type.id)
            .merge(offer(data, type))
  end

  def offer(data, type)
    url = "#{ENV.fetch('FRONTEND_URL', '')}#{type.public_path}" if type.public
    mode = url ? data.to_h.dig('booking', 'offer').presence_in(OFFERS) || 'slots' : 'slots'
    { 'offer' => mode, 'booking_url' => url }.compact
  end

  # «Solo la liga» (lo usan Soporte, Taller y la meta del agente para no pedirle horarios).
  def link_only?(settings) = settings.to_h['offer'] == 'link' && settings.to_h['booking_url'].present?

  # Con «la liga» o «ambas», la cita que el cliente ya reservó en la página pública (este tipo, de aquí en adelante).
  def link_booking(settings, contact)
    return nil unless contact && settings.to_h['booking_url'].present? && settings.to_h['appointment_type_id']

    CaseMeeting.where(contact_id: contact.id, appointment_type_id: settings['appointment_type_id'], booking_source: 'public')
               .where(starts_at: Time.current..).order(:starts_at).first
  end

  # «Pruébalo y lanza» de una campaña: con qué tipo agenda (nil sin tipo).
  def type_text(data, account) = (type = type_for(data, account)) && "Agenda citas de «#{type.name}»."

  def type_for(data, account)
    id = data.to_h.dig('booking', 'appointment_type_id')
    id.present? && account ? AppointmentType.active.find_by(account_id: account.id, id: id) : nil
  end
end
