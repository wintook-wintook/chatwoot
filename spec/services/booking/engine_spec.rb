# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas — el motor de agenda de un tipo de cita: horarios (sin Google, con el horario de cada persona),
# reglas del módulo, reparto, agendar con su tipo, anticipo y confirmación.
RSpec.describe Booking::Engine do
  include ActiveJob::TestHelper

  let(:account) { create(:account, locale: 'es') }
  let(:ana) { create(:user, account: account, name: 'Ana') }
  let(:luis) { create(:user, account: account, name: 'Luis') }
  let(:contact) { create(:contact, account: account, name: 'Mario', email: 'mario@example.com') }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Limpieza facial', minutes: 60, modality: 'in_person').tap do |t|
      t.appointment_type_hosts.create!(user: ana)
    end
  end

  before { travel_to(zone.parse('2026-12-14 08:00')) }

  # lunes

  it 'sin Google: horarios de lunes a viernes de 9 a 18, desde una hora después' do
    slots = described_class.new(type).slots(limit: 3)
    expect(slots.pluck(:starts_at).map { |t| t.in_time_zone(zone).strftime('%a %H:%M') }).to eq(['Mon 09:00', 'Mon 09:30', 'Mon 10:00'])
    expect(slots.first).to include(user_id: ana.id, user_name: 'Ana')
  end

  it 'agenda con su tipo y no deja empalmar' do
    start = zone.parse('2026-12-14 10:00')
    meeting = described_class.new(type).book(starts_at: start, contact: contact, source: 'public')
    expect(meeting).to have_attributes(organizer_id: ana.id, appointment_type_id: type.id, booking_source: 'public')
    expect(meeting.ends_at - meeting.starts_at).to eq(3600)

    expect { described_class.new(type).book(starts_at: start + 30.minutes, contact: contact) }.to raise_error(described_class::Unavailable)
  end

  context 'with el módulo Agenda avanzada' do
    it 'horario por persona, vacaciones, anticipación y tope por día' do
      BookingSchedule.create!(account: account, user: ana, weekly: { '1' => [%w[16:00 18:00]] },
                              exceptions: [{ 'from' => '2026-12-15', 'to' => '2026-12-31', 'note' => 'Vacaciones' }])
      type.update!(rules: { 'min_notice_minutes' => 60, 'max_per_day' => 1, 'max_days_ahead' => 10 })

      slots = described_class.new(type).slots(limit: 10)
      expect(slots.map { |s| s[:starts_at].in_time_zone(zone).strftime('%d %H:%M') }).to eq(['14 16:00', '14 16:30', '14 17:00'])

      described_class.new(type).book(starts_at: zone.parse('2026-12-14 16:00'), contact: contact)
      expect(described_class.new(type).slots(limit: 10)).to be_empty # tope de 1 al día y luego vacaciones
    end

    it 'por turnos reparte al que lleva menos; el cliente puede elegir con quién' do
      type.appointment_type_hosts.create!(user: luis)
      type.update!(assignment: 'round_robin', customer_chooses: true)
      engine = described_class.new(type)
      first = engine.book(starts_at: zone.parse('2026-12-14 10:00'), contact: contact)
      second = engine.book(starts_at: zone.parse('2026-12-14 12:00'), contact: create(:contact, account: account))
      expect([first.organizer_id, second.organizer_id]).to contain_exactly(ana.id, luis.id)

      only_luis = engine.slots(user_id: luis.id, limit: 2)
      expect(only_luis.pluck(:user_id).uniq).to eq([luis.id])
    end

    it 'un recurso no se empalma y el anticipo queda pendiente con confirmación' do
      cabina = BookingResource.create!(account: account, name: 'Cabina 1')
      type.appointment_type_hosts.create!(user: luis)
      type.update!(resource_ids: [cabina.id], deposit: { 'on' => true, 'mode' => 'amount', 'value' => 200, 'hold_hours' => 12 },
                   rules: { 'confirm' => true })
      start = zone.parse('2026-12-14 10:00')
      meeting = described_class.new(type).book(starts_at: start, contact: contact)
      expect(meeting).to have_attributes(booking_resource_id: cabina.id, deposit_status: 'pending', deposit_amount: 200,
                                         confirmation_status: 'pending')
      # Luis está libre, pero la cabina no: a esa hora ya no hay lugar.
      expect { described_class.new(type).book(starts_at: start, contact: create(:contact, account: account)) }
        .to raise_error(described_class::Unavailable)
    end
  end

  # 2026-12-17 (dev.wintook.com): con «Días festivos en México» palomeado, Google contesta notFound para ese calendario
  # y la página de reservas decía que no había horarios.
  describe 'con Google, en la página de reservas (till)' do
    let(:integration) do
      UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@example.com',
                                      tokens: { 'access_token' => 'x', 'refresh_token' => 'y' },
                                      enabled_calendar_ids: ['ana@example.com', 'es-419.mexican#holiday@group.v.calendar.google.com'])
    end
    let(:busy) { [{ 'start' => zone.parse('2026-12-14 09:00').utc.iso8601, 'end' => zone.parse('2026-12-14 12:00').utc.iso8601 }] }

    def slots_with(calendars)
      integration
      service = instance_double(GoogleCalendarService, free_busy: { 'calendars' => calendars })
      allow(GoogleCalendarService).to receive(:new).and_return(service)
      described_class.new(type).slots(limit: 3, till: zone.parse('2026-12-14 23:59'))
    end

    it 'un calendario público de Google que no se deja leer no tira los horarios' do
      slots = slots_with('ana@example.com' => { 'busy' => busy },
                         'es-419.mexican#holiday@group.v.calendar.google.com' => { 'errors' => [{ 'reason' => 'notFound' }] })

      expect(slots.pluck(:starts_at).map { |t| t.in_time_zone(zone).strftime('%H:%M') }).to eq(%w[12:00 12:30 13:00])
    end

    it 'si el que no se lee es uno de la persona, no ofrece nada (no se podría agendar)' do
      slots = slots_with('ana@example.com' => { 'errors' => [{ 'reason' => 'notFound' }] },
                         'es-419.mexican#holiday@group.v.calendar.google.com' => { 'busy' => [] })

      expect(slots).to be_empty
    end
  end

  it 'al cancelar se le ofrece el horario a la lista de espera' do
    waiting = create(:contact, account: account, name: 'Pedro')
    Booking::Waitlist.new(type).add(waiting)
    meeting = described_class.new(type).book(starts_at: zone.parse('2026-12-14 10:00'), contact: contact)
    delivery = instance_double(Surveys::Delivery, deliver: :sent)
    allow(Surveys::Delivery).to receive(:new).and_return(delivery)

    perform_enqueued_jobs(only: Booking::StatusJob) { meeting.update!(status: :cancelled) }
    expect(BookingWaitlistEntry.last).to be_offered
    expect(delivery).to have_received(:deliver).with(include('Pedro').and(include('/reservar/')), subject: anything)
  end

  # 2026-12-18: una bandeja que sigue en UTC no manda; con UTC «martes a las 9» quedaba a las 3 de la mañana.
  it 'la hora del negocio no toma una bandeja en UTC' do
    create(:inbox, account: account, timezone: 'UTC')
    expect(described_class.zone(account).tzinfo.name).to eq('America/Mexico_City')
    create(:inbox, account: account, timezone: 'America/Bogota')
    expect(described_class.zone(account).tzinfo.name).to eq('America/Bogota')
  end
end
