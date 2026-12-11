# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas — Catálogos › Tipos de cita: crear con quién atiende, probar horarios, agendar a mano y reportes.
RSpec.describe 'Tipos de cita' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Admin') }
  let(:contact) { create(:contact, account: account) }
  let(:base) { "/api/v1/accounts/#{account.id}/appointment_types" }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }

  before { travel_to(zone.parse('2026-12-14 08:00')) }

  it 'crea el tipo, da horarios, agenda y reporta' do
    post base, params: { appointment_type: { name: 'Consulta', minutes: 30, modality: 'video', hosts: [{ user_id: admin.id }] } },
               headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    type = response.parsed_body['appointment_type']
    expect(type['hosts'].pluck('user_id')).to eq([admin.id])

    get "#{base}/#{type['id']}/slots", headers: admin.create_new_auth_token
    first = response.parsed_body['slots'].first
    expect(first['user_id']).to eq(admin.id)

    post "#{base}/book", params: { appointment_type_id: type['id'], contact_id: contact.id, starts_at: first['starts_at'] },
                         headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['organizer']).to eq('Admin')

    get "#{base}/report", headers: admin.create_new_auth_token
    expect(response.parsed_body).to include('total' => 1)
    expect(response.parsed_body['by_source']).to eq('agenda' => 1)
  end

  it 'guarda el horario de una persona con sus tramos y excepciones (antes se guardaba vacío)' do
    weekly = { '1' => [%w[12:00 14:00]], '2' => [%w[16:00 18:00]], '3' => [%w[18:30 22:00], %w[25:00 26:00]] }
    exceptions = [{ from: '2026-12-24', to: '2026-12-25', note: 'Navidad', hours: [%w[10:00 12:00]] }]
    put "#{base}/schedules", params: { schedules: [{ user_id: admin.id, weekly: weekly, exceptions: exceptions }] },
                             headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)

    schedule = BookingSchedule.find_by(account_id: account.id, user_id: admin.id)
    expect(schedule.weekly).to eq('1' => [%w[12:00 14:00]], '2' => [%w[16:00 18:00]], '3' => [%w[18:30 22:00]]) # la mala se tira
    expect(schedule.exceptions).to eq([{ 'from' => '2026-12-24', 'to' => '2026-12-25', 'note' => 'Navidad',
                                         'hours' => [%w[10:00 12:00]] }])
  end
end
