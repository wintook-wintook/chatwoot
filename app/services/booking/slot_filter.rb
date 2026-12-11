# frozen_string_literal: true

# Plan-Agenda-Citas — los horarios que da Google (AvailabilitySlotService) pasados por las reglas del tipo de cita
# (Booking::Rules: horario por persona, anticipación, tiempo entre citas, tope por día, quién hace el servicio, recursos).
# Responde igual que el servicio de siempre (call / slot_for / …): la habilidad de citas del agente no cambia.
class Booking::SlotFilter
  ROUNDS = 6

  def initialize(type, inner, services: -> { [] })
    @type = type
    @inner = inner
    @rules = Booking::Rules.new(type)
    @services = services
  end

  def call(from: nil)
    found = []
    cursor = from
    ROUNDS.times do
      batch = @inner.call(from: cursor)
      break if batch.empty?

      found.concat(batch.select { |slot| allowed?(slot) })
      break if found.size >= ContactTrackings::AvailabilitySlotService::MAX_SLOTS

      cursor = batch.last[:slot] + 1.minute
    end
    found.first(ContactTrackings::AvailabilitySlotService::MAX_SLOTS)
  end

  def slot_for(start)
    slot = @inner.slot_for(start)
    slot if slot && allowed?(slot)
  end

  def respond_to_missing?(name, include_private = false) = @inner.respond_to?(name, include_private) || super

  def method_missing(name, ...)
    @inner.respond_to?(name) ? @inner.public_send(name, ...) : super
  end

  private

  def allowed?(slot)
    user_id = UserCalendarIntegration.where(id: slot[:calendar_integration_id]).pick(:user_id)
    user_id.present? && @rules.check(user_id, slot[:slot], slot[:end_time], services: Array(@services.call)).nil?
  end
end
