# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas (Agenda avanzada) — la página pública de reservas.
RSpec.describe 'Reservas públicas' do
  let(:account) { create(:account, locale: 'es') }
  let(:ana) { create(:user, account: account, name: 'Ana') }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Corte de cabello', minutes: 30, public: true,
                            deposit: { 'on' => true, 'mode' => 'amount', 'value' => 100, 'instructions' => 'Transferencia a la cuenta 123' })
                   .tap { |t| t.appointment_type_hosts.create!(user: ana) }
  end

  before { travel_to(zone.parse('2026-12-14 08:00')) }

  it 'muestra horarios, reserva (da de alta al cliente) y pide el anticipo' do
    get type.public_path
    expect(response.body).to include('Corte de cabello', 'Diciembre 2026', 'Confirmar cita')
    expect(response.body).to include('data-day="2026-12-14"') # el calendario marca los días con lugar
    get type.public_path, params: { date: '2026-12-15' }
    expect(response.body).to include('Martes 15 diciembre')

    post type.public_path, params: { starts_at: zone.parse('2026-12-14 11:00').iso8601, name: 'Laura', phone: '5512345678' }
    expect(response.body).to include('Tu cita quedó', 'Transferencia a la cuenta 123')
    meeting = CaseMeeting.last
    expect(meeting).to have_attributes(appointment_type_id: type.id, booking_source: 'public', deposit_status: 'pending')
    expect(meeting.contact).to have_attributes(name: 'Laura', phone_number: '+525512345678')
  end

  it 'sin el módulo, o si el tipo no es público, no existe' do
    type.update!(public: false)
    get type.public_path
    expect(response).to have_http_status(:not_found)
    expect(response.body).to include('Esta página de reservas no está disponible') # un aviso, no un error

    get '/reservar/no-existe'
    expect(response).to have_http_status(:not_found)
  end
end
