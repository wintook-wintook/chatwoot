# frozen_string_literal: true

# Asistente (Dali) — Plan-Agenda-Citas: agendar con un tipo de cita y sus reglas (Booking::Engine), igual que los agentes.
#   booking_slots(appointment_type, desde, con)   horarios libres de ese tipo
#   propose_booking(...)                          la cita en una tarjeta para confirmar (Assistant::BookingRunner)
# Se incluye en Assistant::Tools.
module Assistant::BookingTools
  def tool_booking_slots(args)
    type = booking_type(args['appointment_type'])
    return { error: 'No encontré ese tipo de cita.', tipos: booking_types.pluck(:name) } unless type

    from = args['desde'].present? ? (Time.zone.parse(args['desde'].to_s) rescue nil) : nil # rubocop:disable Style/RescueModifier
    slots = Booking::Engine.new(type).slots(from: from || Time.current, user_id: booking_host(type, args['con']), limit: 6)
    { appointment_type_id: type.id, tipo: type.name, minutos: type.minutes,
      horarios: slots.map { |s| { inicio: s[:starts_at].in_time_zone(@zone).iso8601, con: s[:user_name], user_id: s[:user_id] } } }
  end

  def prepare_booking(args)
    type = booking_type(args['appointment_type_id'] || args['appointment_type']) || raise(ArgumentError, 'No encontré ese tipo de cita.')
    contact = contacts.find(args['contact_id'])
    starts = Time.zone.parse(args['starts_at'].to_s) || raise(ArgumentError, 'Falta el horario.')
    payload = { 'appointment_type_id' => type.id, 'contact_id' => contact.id, 'starts_at' => starts.iso8601,
                'user_id' => args['user_id'].presence&.to_i, 'notes' => args['notes'].to_s.first(500).presence }.compact
    [payload, booking_labels(type, contact, starts)]
  end

  private

  def booking_labels(type, contact, starts)
    { 'rows' => [['Tipo de cita', type.name], ['Cliente', client_name(contact)], ['Cuándo', Booking::Format.time(starts.in_time_zone(@zone))]] }
  end

  def booking_types = AppointmentType.active.where(account_id: @account.id).ordered

  def booking_type(value)
    return if value.blank?

    wanted = I18n.transliterate(value.to_s.downcase)
    booking_types.find_by(id: value.to_s.to_i) || booking_types.find { |t| I18n.transliterate(t.name.downcase).include?(wanted) }
  end

  def booking_host(type, name)
    return if name.blank? || !type.customer_chooses

    words = I18n.transliterate(name.to_s.downcase).split
    type.hosts.find { |u| words.intersect?(I18n.transliterate(u.name.to_s.downcase).split) }&.id
  end
end
