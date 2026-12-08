# frozen_string_literal: true

# Plan-Agenda-Citas — el agente con un tipo de cita (motor2['booking']['appointment_type_id'], «Agenda citas» en su
# ficha): quién atiende, cuánto dura, la modalidad, el lugar y si el cliente elige con quién salen del tipo, no de los
# campos del agente. Sin tipo (o con el tipo desactivado), el agente queda exactamente como estaba.
#
#   Booking::AgentSettings.apply(motor2_data, settings, account) → settings (los de siempre o con los del tipo)
module Booking::AgentSettings
  KINDS = { 'in_person' => 'oficina', 'call' => 'llamada', 'video' => 'videollamada', 'on_site' => 'visita' }.freeze

  module_function

  def apply(data, settings, account)
    type = type_for(data, account)
    return settings unless type

    settings.merge('user_ids' => type.host_ids, 'minutes' => type.minutes, 'kind' => KINDS[type.modality], 'label' => type.name,
                   'location' => type.location.to_s, 'services' => type.duration_mode == 'services' || settings['services'] == true,
                   'choose_host' => type.customer_chooses, 'appointment_type_id' => type.id)
  end

  def type_for(data, account)
    id = data.to_h.dig('booking', 'appointment_type_id')
    id.present? && account ? AppointmentType.active.find_by(account_id: account.id, id: id) : nil
  end
end
