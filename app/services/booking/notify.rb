# frozen_string_literal: true

# Plan-Agenda-Citas — un aviso al cliente de su cita: por su conversación (WhatsApp con la ventana de 24 h abierta) o por
# correo (Surveys::Delivery hace lo mismo). → :sent | :email | :pending
class Booking::Notify
  def initialize(meeting)
    @meeting = meeting
  end

  def deliver(text)
    return :pending unless @meeting.contact

    Surveys::Delivery.new(@meeting.account, @meeting.contact).deliver(text, subject: @meeting.appointment_type&.name || @meeting.title)
  end
end
