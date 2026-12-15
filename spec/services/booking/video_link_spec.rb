# frozen_string_literal: true

require 'rails_helper'

# 2026-12-15: la liga de la videollamada. Antes toda cita espejada en Google llevaba Meet (también las presenciales) y el
# cliente solo la recibía si tenía correo. Ahora sale solo en videollamadas, al agendar, y va en lo que recibe el cliente.
RSpec.describe Booking::VideoLink do
  let(:account) { create(:account, locale: 'es') }
  let(:ana) { create(:user, account: account, name: 'Ana') }
  let(:contact) { create(:contact, account: account, name: 'Mario López', phone_number: '+525512345678') }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Asesoría', minutes: 30, modality: 'video', public: true)
                   .tap { |t| t.appointment_type_hosts.create!(user: ana) }
  end
  let(:google) { instance_double(GoogleCalendarService) }
  let(:event) do
    { 'id' => 'ev1', 'conferenceData' => { 'entryPoints' => [{ 'entryPointType' => 'video', 'uri' => 'https://meet.google.com/abc-defg-hij' }] } }
  end

  before do
    travel_to(zone.parse('2026-12-14 08:00'))
    allow(GoogleCalendarService).to receive(:new).and_return(google)
    allow(google).to receive_messages(create_event: event, free_busy: { 'calendars' => {} })
    allow(Cases::Meetings::PushChannelService).to receive(:new).and_return(instance_double(Cases::Meetings::PushChannelService,
                                                                                           ensure_channel!: true))
    allow_any_instance_of(Account).to receive(:feature_enabled?).and_call_original # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Account).to receive(:feature_enabled?).with('google_calendar').and_return(true) # rubocop:disable RSpec/AnyInstance
  end

  def book
    allow_any_instance_of(Booking::Engine).to receive(:free_host).and_return(ana) # rubocop:disable RSpec/AnyInstance
    Booking::Engine.new(type).book(starts_at: zone.parse('2026-12-15 11:00'), contact: contact, source: 'public')
  end

  def google!
    UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@empresa.com', tokens: {})
  end

  it 'videollamada con Meet: la liga sale al agendar, una sola vez, y va en la confirmación y el recordatorio' do
    google!
    meeting = book
    expect(meeting.reload.meeting_url).to eq('https://meet.google.com/abc-defg-hij')
    expect(google).to have_received(:create_event).with(hash_including(with_meet: true)).once
    expect(described_class.line(meeting)).to eq('Entra aquí a tu videollamada: https://meet.google.com/abc-defg-hij')

    Cases::MeetingSyncJob.perform_now(meeting.id, 'create') # el job de después ya la encuentra hecha
    expect(google).to have_received(:create_event).once

    result = described_class.for_agent({ ok: true, nota: 'Confírmale.' }, meeting)
    expect(result[:videollamada]).to include('meet.google.com')
    allow(Booking::Notify).to receive(:new).and_return(notify = instance_double(Booking::Notify, deliver: :whatsapp))
    Booking::ReminderJob.perform_now(meeting.id, meeting.starts_at.iso8601)
    expect(notify).to have_received(:deliver).with(include('Entra aquí a tu videollamada: https://meet.google.com/abc-defg-hij'))
  end

  it 'una cita presencial de un tipo ya no lleva Meet; las de la Agenda sin tipo, como siempre' do
    google!
    type.update!(modality: 'in_person')
    meeting = book
    Cases::MeetingSyncJob.perform_now(meeting.id, 'create')
    expect(google).to have_received(:create_event).with(hash_including(with_meet: false))
    expect(described_class.line(meeting.reload)).to be_nil

    plain = CaseMeeting.create!(account: account, contact: contact, title: 'Junta', organizer: ana,
                                starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
    expect(described_class.meet?(plain)).to be(true)
  end

  it 'siempre la misma liga: va en la cita sin pedirle nada a Google' do
    type.update!(rules: { video_link: 'fixed', video_url: 'https://zoom.us/j/123' })
    meeting = book
    expect(meeting.reload.meeting_url).to eq('https://zoom.us/j/123')
    expect(described_class.line(meeting)).to include('https://zoom.us/j/123')
  end

  it 'sin Google conectado: la de respaldo; sin respaldo, no hay liga ni se promete' do
    type.update!(rules: { video_url: 'https://zoom.us/j/999' })
    expect(book.reload.meeting_url).to eq('https://zoom.us/j/999')

    type.update!(rules: {})
    allow_any_instance_of(Booking::Engine).to receive(:free_host).and_return(ana) # rubocop:disable RSpec/AnyInstance
    meeting = Booking::Engine.new(type.reload).book(starts_at: zone.parse('2026-12-15 13:00'), contact: contact, source: 'public')
    expect(described_class.line(meeting.reload)).to be_nil
  end

  it 'si Google no la da al agendar: «en un momento» y le llega en cuanto el espejo la tiene' do
    google!
    allow(google).to receive(:create_event).and_raise(StandardError, 'Google caído')
    meeting = book
    expect(described_class.line(meeting.reload)).to eq('En un momento te mando la liga de la videollamada.')

    allow(google).to receive(:create_event).and_return(event)
    allow(Booking::Notify).to receive(:new).and_return(notify = instance_double(Booking::Notify, deliver: :whatsapp))
    Cases::MeetingSyncJob.perform_now(meeting.id, 'create')
    expect(notify).to have_received(:deliver).with(include('https://meet.google.com/abc-defg-hij'))
    expect(described_class.pending?(meeting)).to be(false)
  end

  it 'el tipo guarda solo ligas válidas' do
    type.update!(rules: { video_link: 'fixed', video_url: 'no es liga' })
    expect(type.reload.rules).to include('video_link' => 'fixed')
    expect(type.rules).not_to have_key('video_url')
    expect(type.video_link).to eq('fixed')
    type.update!(modality: 'call')
    expect(type.video_link).to be_nil
  end
end
