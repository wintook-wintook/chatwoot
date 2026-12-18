# frozen_string_literal: true

require 'rails_helper'

# proyecto@bot_seguimiento_calendar
RSpec.describe ContactTrackings::AvailabilitySlotService do
  subject(:service) { described_class.new(calendar_integration_ids: [1, 2]) }

  describe '#within_work_hours? con working_hours del inbox (Opción A)' do
    def wh(day, open_h = nil, close_h = nil, closed: false)
      instance_double(WorkingHour, day_of_week: day, closed_all_day?: closed,
                                   open_hour: open_h, open_minutes: 0, close_hour: close_h, close_minutes: 0)
    end

    let(:tz) { 'America/Mexico_City' }
    # lunes 09–13; martes y domingo cerrados
    let(:working_hours) { [wh(1, 9, 13), wh(2, closed: true), wh(0, closed: true)] }

    subject(:service) do
      described_class.new(calendar_integration_ids: [1], timezone: tz, working_hours: working_hours)
    end

    it 'acepta un slot dentro de la ventana del lunes' do
      start = Time.find_zone(tz).local(2026, 6, 15, 9, 0) # lunes 09:00
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(true)
    end

    it 'rechaza un slot que termina pasado el cierre (12:45–13:15 > 13:00)' do
      start = Time.find_zone(tz).local(2026, 6, 15, 12, 45)
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(false)
    end

    it 'rechaza un día cerrado (martes)' do
      start = Time.find_zone(tz).local(2026, 6, 16, 10, 0) # martes
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(false)
    end
  end

  describe '#within_work_hours? sin working_hours (default 9–18 lun–vie)' do
    let(:tz) { 'America/Mexico_City' }
    subject(:service) { described_class.new(calendar_integration_ids: [1], timezone: tz) }

    it 'acepta lunes 10:00' do
      start = Time.find_zone(tz).local(2026, 6, 15, 10, 0)
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(true)
    end

    it 'rechaza sábado' do
      start = Time.find_zone(tz).local(2026, 6, 20, 10, 0) # sábado
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(false)
    end

    it 'rechaza fuera del horario (18:00)' do
      start = Time.find_zone(tz).local(2026, 6, 15, 18, 0)
      expect(service.send(:within_work_hours?, start, start + 30.minutes)).to be(false)
    end
  end

  describe '#balance_slots (reparto entre agentes)' do
    def slot(time, agent_id)
      { slot: time, end_time: time + 30.minutes, agent_name: "Agente #{agent_id}", calendar_integration_id: agent_id }
    end

    it 'no ofrece el mismo horario dos veces y reparte entre los dos agentes' do
      times = (1..6).map { |i| Time.current.change(hour: 9, min: 0) + (i * 30).minutes }
      slots_by_agent = {
        1 => times.map { |t| slot(t, 1) },
        2 => times.map { |t| slot(t, 2) }
      }

      result = service.send(:balance_slots, slots_by_agent)

      expect(result.size).to eq(5)
      expect(result.map { |s| s[:slot] }.uniq.size).to eq(5) # sin horarios repetidos
      counts = result.group_by { |s| s[:calendar_integration_id] }.transform_values(&:size)
      expect(counts.keys).to contain_exactly(1, 2)            # aparecen ambos agentes
      expect(counts.values.max).to be <= 3                    # ninguno acapara (≈ 3/2)
    end

    it 'usa los horarios de un agente cuando el otro no tiene disponibilidad temprana' do
      morning = [Time.current.change(hour: 9, min: 0), Time.current.change(hour: 9, min: 30)]
      afternoon = [Time.current.change(hour: 15, min: 0)]

      result = service.send(:balance_slots, {
                              1 => morning.map { |t| slot(t, 1) },
                              2 => afternoon.map { |t| slot(t, 2) }
                            })

      expect(result.size).to eq(3)
      expect(result.map { |s| s[:slot] }).to eq([morning[0], morning[1], afternoon[0]]) # orden cronológico
    end
  end

  # proyecto@hoja_buscar, pieza 3 — @agendar_calendar(horario=24h) y servicios largos.
  describe 'horario de 24 h y duración larga' do
    let(:tz) { 'America/Mexico_City' }

    it 'con ALL_DAY acepta domingo a las 03:00 y un servicio que cruza la medianoche' do
      service = described_class.new(calendar_integration_ids: [1], timezone: tz, working_hours: described_class::ALL_DAY)
      domingo = Time.find_zone(tz).local(2026, 8, 2, 3, 0)
      noche = Time.find_zone(tz).local(2026, 6, 1, 18, 0)

      expect(service.send(:within_work_hours?, domingo, domingo + 1.hour)).to be(true)
      expect(service.send(:within_work_hours?, noche, noche + 6.hours)).to be(true)
      expect(service.working_day?(domingo.to_date)).to be(true)
    end

    it 'un servicio largo se ofrece cada hora, no cada «duración»' do
      service = described_class.new(calendar_integration_ids: [1], timezone: tz, slot_duration: 16 * 60,
                                    working_hours: described_class::ALL_DAY)
      integration = instance_double(UserCalendarIntegration, id: 1, user: nil)
      allow(service).to receive(:calendar_name_for).and_return('TP-64')
      desde = Time.find_zone(tz).local(2026, 10, 5, 7, 0)

      slots = service.send(:free_slots_for, integration, 'c64', [], desde, desde + 1.day)
      expect(slots.map { |s| s[:slot].strftime('%H:%M') }).to eq(%w[07:00 08:00 09:00 10:00 11:00])
      expect(slots.first[:end_time] - slots.first[:slot]).to eq(16.hours)
    end

    it 'una cita corta sigue igual: cada 30 minutos' do
      expect(described_class.new(calendar_integration_ids: [1]).send(:step)).to eq(30)
    end
  end

  # F7 (26/09/2026): Google rechaza freeBusy de más de 90 días («timeRangeTooLong»).
  describe '#free_for_period' do
    let(:tz) { 'America/Mexico_City' }
    let(:user) { create(:user) }
    let!(:integration) do
      UserCalendarIntegration.create!(account: user.accounts.first || create(:account), user: user, google_email: 'a@b.com', tokens: {})
    end
    let(:service) do
      described_class.new(calendar_integration_ids: [integration.id], timezone: tz, booking_calendars: { integration.id.to_s => %w[c1 c2] })
    end
    let(:desde) { Time.find_zone(tz).local(2026, 11, 1) }

    before { allow(service).to receive(:calendar_name_for) { |_i, gcal| gcal.upcase } }

    it 'consulta en tramos de 60 días y ofrece solo los libres todo el periodo' do
      allow(service).to receive(:fetch_busy_periods) do |_i, cals, _desde, _hasta|
        cals == ['c2'] ? [{ start: desde + 100.days, end: desde + 101.days }] : []
      end

      libres = service.free_for_period(desde, desde + 181.days)
      expect(libres.pluck(:google_calendar_id)).to eq(['c1'])
      expect(service).to have_received(:fetch_busy_periods).with(integration, ['c1'], anything, anything).exactly(4).times
      expect(libres.first).to include(all_day: true, calendar_name: 'C1')
    end
  end

  describe 'el horario ofrecido es el que se confirma' do
    let(:tz) { 'America/Mexico_City' }
    let(:user) { create(:user, name: 'Ana López') }
    let!(:integration) do
      UserCalendarIntegration.create!(account: user.accounts.first || create(:account), user: user, google_email: 'a@b.com', tokens: {})
    end

    before { travel_to Time.find_zone(tz).local(2026, 11, 16, 8, 7) } # lunes

    after { travel_back }

    [15, 30, 45, 60, 90].each do |minutes|
      it "con citas de #{minutes} min, slot_for acepta cada horario que ofreció call" do
        service = described_class.new(calendar_integration_ids: [integration.id], timezone: tz, slot_duration: minutes)
        allow(service).to receive_messages(fetch_busy_periods: [], calendar_name_for: nil)

        offered = service.call
        expect(offered).not_to be_empty
        offered.each { |o| expect(service.slot_for(o[:slot])&.dig(:slot)).to eq(o[:slot]) }
      end
    end

    it 'sin poder leer Google: no es «ocupado», es calendario sin acceso (y de quién)' do
      service = described_class.new(calendar_integration_ids: [integration.id], timezone: tz)
      allow(service).to receive(:fetch_busy_periods).and_return(nil)

      expect(service.slot_for(Time.find_zone(tz).local(2026, 11, 17, 10))).to be_nil
      expect(service.calendars_unreadable?).to be(true)
      expect(service.unreadable_users).to eq(['Ana López'])

      allow(service).to receive_messages(fetch_busy_periods: [], calendar_name_for: nil)
      service.slot_for(Time.find_zone(tz).local(2026, 11, 17, 10))
      expect(service.calendars_unreadable?).to be(false)
    end
  end

  # 2026-12-17 (dev.wintook.com): con «Días festivos en México» palomeado, Google contesta notFound y nadie ofrecía horarios.
  describe '#fetch_busy_periods con un calendario que no se deja leer' do
    let(:integration) { instance_double(UserCalendarIntegration, id: 7) }
    let(:holiday) { 'es-419.mexican#holiday@group.v.calendar.google.com' }
    let(:busy) { { 'start' => '2026-12-14T15:00:00Z', 'end' => '2026-12-14T16:00:00Z' } }

    def periods(calendars)
      allow(GoogleCalendarService).to receive(:new).and_return(instance_double(GoogleCalendarService, free_busy: { 'calendars' => calendars }))
      service.send(:fetch_busy_periods, integration, ['ana@example.com', holiday], Time.current, 1.day.from_now)
    end

    it 'un calendario público de Google se salta y lo ocupado de la persona sigue contando' do
      result = periods('ana@example.com' => { 'busy' => [busy] }, holiday => { 'errors' => [{ 'reason' => 'notFound' }] })

      expect(result).to eq([{ start: Time.zone.parse(busy['start']), end: Time.zone.parse(busy['end']) }])
    end

    it 'si el que falla es el de la persona: no se pudo leer (nil)' do
      expect(periods('ana@example.com' => { 'errors' => [{ 'reason' => 'notFound' }] }, holiday => { 'busy' => [] })).to be_nil
    end
  end
end
