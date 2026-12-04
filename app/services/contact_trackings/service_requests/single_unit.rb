# frozen_string_literal: true

# ================================================================================
# proyecto@solicitudes — LOS HORARIOS DE UNA UNIDAD NOMBRADA (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# Lo usa Scheduler (para NamedUnit). «¿El TP-64 no lo tienes disponible?»: los horarios de ESA
# unidad (la fila de la hoja que la nombra), a la fecha y hora del servicio, sin los filtros de la
# búsqueda. Las opciones salen y se eligen como siempre (Scheduler#offer, Choice).
# ================================================================================
module ContactTrackings::ServiceRequests::SingleUnit
  def plan_unit(ticket, number, fila)
    datos = ticket.metadata[ContactTrackings::ServiceRequests::Registry::META_KEY].to_h
    sin_horario = unit_blocker(ticket, datos)
    return sin_horario if sin_horario

    gcal = ContactTrackings::SheetLookup.calendar_id(cell(fila, @spec.returns.first))
    salida = ContactTrackings::SheetCalendars.narrow(@tracking, [gcal].compact_blank)
    return plain_plan(ticket, 'esa unidad no está en la agenda') unless salida.status == :ok

    single(ticket, gcal, fila)
    offer(ticket, number, availability(datos, salida.booking_calendars), requested_at(datos), datos)
  end

  def unit_rows
    @spec ? sheet_rows : []
  end

  private

  def unit_blocker(ticket, datos)
    return plain_plan(ticket, nil) if requested_at(datos).nil? || datos['time'].blank?

    plain_plan(ticket, 'esa fecha ya pasó') if requested(datos).past?(@timezone)
  end

  def plain_plan(ticket, nota)
    ContactTrackings::ServiceRequests::Scheduler::Plan.new(ticket: ticket, offers: [], note: nota)
  end

  def single(ticket, gcal, fila)
    @units = { gcal => describe_unit(fila) }.compact_blank
    @taken = ContactTrackings::ServiceRequests::Taken.new(ticket)
    @excluded = []
    @single = gcal
  end

  # Con una sola unidad, si otro servicio la tiene a esa hora no hay hora exacta (las siguientes sí).
  def free_finder(buscador, datos, ocupadas)
    return (ocupadas.include?(@single) ? nil : buscador) if @single

    ocupadas.empty? ? buscador : slot_service(datos, excluir: ocupadas)
  end
end
