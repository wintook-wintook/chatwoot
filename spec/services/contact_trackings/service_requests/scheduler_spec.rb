require 'rails_helper'

RSpec.describe ContactTrackings::ServiceRequests::Scheduler do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:tracking) { create(:contact_tracking, account: account, inbox: inbox, conversation: conversation) }
  let(:case_type) { CaseType.create!(account: account, name: 'Solicitud de transporte', color: '#3b82f6') }
  let(:ruta) do
    ContactTrackings::RouteMap::Route.new(name: 's', escalation: '@solicitudes -> @crear_ticket -> @agendar_calendar(duracion=?, horario=24h) ' \
                                                                 '-> {{hoja_buscar: Equipos | tipo=? | Calendar_ID}}')
  end
  let(:buscador) { instance_double(ContactTrackings::AvailabilitySlotService) }
  let(:tz) { 'America/Mexico_City' }
  let(:pedido) { Time.find_zone(tz).local(2027, 10, 5, 9) }

  def slot(hora, cal = 'TP-1')
    inicio = Time.find_zone(tz).local(2027, 10, 5, hora)
    { slot: inicio, end_time: inicio + 3.hours, calendar_integration_id: 1, google_calendar_id: cal, calendar_name: cal }
  end

  def caso(datos)
    CaseTicket.create!(account: account, conversation: conversation, contact: conversation.contact, case_type: case_type, title: 'x',
                       metadata: { 'servicio' => { 'equipment_type' => 'plana', 'duration_text' => '3 horas' }.merge(datos) })
  end

  def planear(datos)
    agenda = described_class.new(tracking: tracking, route: ruta, timezone: tz)
    allow(agenda).to receive(:slot_service).and_return(buscador)
    agenda.plan(caso(datos), 1)
  end

  it 'con hora pedida libre, esa como A y las 2 siguientes horas libres (D3, SSUSA 22/10)' do
    # la misma hora en otra unidad (9:00 TP-2) no cuenta como otra opción
    allow(buscador).to receive_messages(slot_for: slot(9), call: [slot(9), slot(9, 'TP-2'), slot(10, 'TP-2'), slot(11), slot(12)])

    plan = planear('date' => '2027-10-05', 'time' => '09:00')
    expect(plan.offers.map { |o| [o['code'], Time.zone.parse(o['slot']).in_time_zone(tz).hour, o['calendar_name']] })
      .to eq([['1A', 9, 'TP-1'], ['1B', 10, 'TP-2'], ['1C', 11, 'TP-1']])
    expect([plan.exact, plan.note]).to eq([true, 'sí hay a las 09:00'])
  end

  it 'sin nada el día pedido, lo dice y ofrece lo más cercano' do
    otro_dia = slot(9).transform_values { |v| v.is_a?(Time) ? v + 1.day : v }
    allow(buscador).to receive_messages(slot_for: nil, call: [otro_dia])

    plan = planear('date' => '2027-10-05', 'time' => '09:00')
    expect(plan.note).to eq('no hay horario el martes 5; lo más cercano es')
  end

  it 'con hora ocupada, lo dice y ofrece las siguientes' do
    allow(buscador).to receive_messages(slot_for: nil, call: [slot(10), slot(11), slot(12), slot(13)])

    plan = planear('date' => '2027-10-05', 'time' => '09:00')
    expect([plan.note, plan.offers.size, plan.exact]).to eq(['a las 09:00 no hay; estas son las más cercanas', 3, false])
  end

  it 'sin hora no lista la agenda: pide la hora' do
    allow(buscador).to receive(:call)

    plan = planear('date' => '2027-10-05')
    expect([plan.need_time, plan.offers]).to eq([true, []])
    expect(buscador).not_to have_received(:call)
  end

  it 'fecha pasada o equipo que no está en la hoja' do
    expect(planear('date' => '2020-01-01').note).to eq('esa fecha ya pasó')

    agenda = described_class.new(tracking: tracking, route: ruta, timezone: tz)
    allow(agenda).to receive(:slot_service).and_return(nil)
    expect(agenda.plan(caso('date' => '2027-10-05'), 1).note).to eq('no tengo plana en el catálogo')
  end

  it 'sin el tipo pedido, la búsqueda relacionada quita el filtro de texto y deja el de capacidad (observación SSUSA 1)' do
    ruta_capacidad = ContactTrackings::RouteMap::Route.new(name: 's', escalation: '@solicitudes -> @agendar_calendar ' \
                                                                                  '-> {{hoja_buscar: Equipos | tipo=?; peso_max_t>=? | Calendar_ID}}')
    agenda = described_class.new(tracking: tracking, route: ruta_capacidad, timezone: tz)

    expect(agenda.send(:related_spec).filters.map(&:column)).to eq(['peso_max_t'])
    expect(described_class.new(tracking: tracking, route: ruta, timezone: tz).send(:related_spec)).to be_nil
  end

  it 'una renta de 6 meses ofrece los equipos libres todo el periodo (F7)' do
    libre = slot(0).merge(all_day: true, calendar_name: 'GR-90')
    allow(buscador).to receive(:free_for_period).and_return([libre])

    plan = planear('date' => '2027-11-01', 'duration_text' => '6 meses')
    expect(buscador).to have_received(:free_for_period).with(Time.find_zone(tz).local(2027, 11, 1), Time.find_zone(tz).local(2028, 5, 1))
    expect(plan.offers.first).to include('code' => '1A', 'all_day' => true)
  end

  it 'describe la unidad con etiquetas legibles y nunca placas, serie ni tracto (SSUSA 22/10)' do
    con_columnas = ContactTrackings::RouteMap::Route.new(
      name: 's', escalation: '@solicitudes -> {{hoja_buscar: Equipos | tipo=? | ' \
                             'Calendar_ID, tipo, peso_max_t, largo_m, placas, serie, tracto, marca}}'
    )
    fila = { 'Calendar_ID' => 'c1', 'tipo' => 'Cama baja (piso bajo, para carga alta)', 'peso_max_t' => '40', 'largo_m' => '16.15',
             'placas' => '94UF4L', 'serie' => 'X1', 'tracto' => 'TR-9', 'marca' => 'Fruehauf' }

    descripcion = described_class.new(tracking: tracking, route: con_columnas, timezone: tz).send(:describe_unit, fila)
    expect(descripcion).to eq('Cama baja · 40 t · 16.15 m · Marca: Fruehauf')
  end

  describe '27/11/2026 (pruebas con la guía de SSUSA)' do
    it '«para hoy» sin hora no sale como fecha pasada: pide la hora' do
      travel_to(Time.find_zone(tz).local(2027, 10, 5, 17)) do
        plan = planear('date' => '2027-10-05')
        expect([plan.note, plan.need_time]).to eq([nil, true])
      end
    end

    it 'lo más parecido se busca con el peso de la carga, no con la capacidad del equipo que no está' do
      agenda = described_class.new(tracking: tracking, route: ruta, timezone: tz)

      expect(agenda.send(:related_text, { 'weight_t' => 9.0, 'capacity_t' => 50.0 }, 'grúa 50.0 t 9.0 t')).to eq('9.0 t')
      expect(agenda.send(:related_text, { 'capacity_t' => 50.0 }, 'grúa 50.0 t')).to eq('grúa 50.0 t')
    end

    it 'si lo más parecido tampoco tiene horario, dice que no tiene ese equipo' do
      agenda = described_class.new(tracking: tracking, route: ruta, timezone: tz)
      plan = described_class::Plan.new(offers: [], note: 'a las 11:00 no hay, ni más tarde ese día')

      agenda.send(:mark_related, plan, { 'equipment_type' => 'grúa' })
      expect(plan.note).to eq('no tengo grúa; y lo más parecido: a las 11:00 no hay, ni más tarde ese día')
    end
  end

  describe '03/12/2026 (conv. 72 de SSUSA)' do
    let(:con_orden) do
      ContactTrackings::RouteMap::Route.new(name: 's', escalation: '@solicitudes -> @agendar_calendar -> {{hoja_buscar: Equipos | ' \
                                                                   'tipo~?; peso_max_t>=? | Calendar_ID | orden: peso_max_t menor}}')
    end

    it 'lo más parecido conserva el «orden:» de la directiva (antes salía el low boy de 60 t primero)' do
      agenda = described_class.new(tracking: tracking, route: con_orden, timezone: tz)

      expect(agenda.send(:related_spec).order.to_h.slice(:column, :direction)).to eq(column: 'peso_max_t', direction: 'menor')
    end

    it 'con [SIN EQUIPO] en el prompt, ese texto dice lo que no hay ({equipo} = lo pedido); sin ella, el de siempre' do
      tracking.update!(complementary_prompt: "[SIN EQUIPO]\nNo manejo {equipo}: con este canal agendo remolques. Para tu carga me sirve:\n\n[ROL]\nx")
      agenda = described_class.new(tracking: tracking, route: con_orden, timezone: tz)

      expect(agenda.send(:related_note, { 'equipment_type' => 'torton' }))
        .to eq('No manejo torton: con este canal agendo remolques. Para tu carga me sirve:')
      tracking.update!(complementary_prompt: '[ROL]\nx')
      expect(described_class.new(tracking: tracking, route: con_orden, timezone: tz).send(:related_note, { 'equipment_type' => 'torton' }))
        .to eq('no tengo torton; lo más parecido que tengo:')
    end
  end
end
