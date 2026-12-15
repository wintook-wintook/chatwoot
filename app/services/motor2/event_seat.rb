# frozen_string_literal: true

# Campaña «Invitar» — el lugar del contacto en el evento (Eventos): confirmó o canceló. Lo usan la herramienta de la plática
# (Motor2::Skills::CampaignAttendance) y lo que pasa al terminar (Motor2::Functions::CampaignSellerOutcomes).
# En la Prueba real no se apunta a nadie: el evento es de verdad.
module Motor2::EventSeat
  module_function

  def call(event, contact, status, campaign: nil)
    return if event.nil? || contact.nil? || campaign&.test_of_id

    seat = event.attendees.find_or_initialize_by(contact: contact) { |a| a.account_id = event.account_id }
    return if seat.attended? # ya asistió: lo que diga después no lo borra

    seat.source = 'agent' if seat.new_record?
    seat.update!(status: status)
  end
end
