# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas — Dali agenda con un tipo de cita: ve horarios y, al confirmar, agenda con sus reglas.
RSpec.describe Assistant::BookingTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator, name: 'Ana') }
  let(:contact) { create(:contact, account: account, name: 'Mario') }
  let(:grant) { Access::Grant.new(nil, nil) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: grant, zone: zone) }
  let!(:type) do
    AppointmentType.create!(account: account, name: 'Limpieza facial', minutes: 60).tap { |t| t.appointment_type_hosts.create!(user: user) }
  end

  before { travel_to(zone.parse('2026-12-14 08:00')) }

  it 'horarios del tipo y la cita confirmada con su tipo y origen «dali»' do
    slots = tools.call('booking_slots', { 'appointment_type' => 'limpieza' })[:result]
    expect(slots[:tipo]).to eq('Limpieza facial')
    start = slots[:horarios].first[:inicio]

    proposal = tools.call('propose_booking', { 'appointment_type_id' => type.id, 'contact_id' => contact.id, 'starts_at' => start })[:proposal]
    expect(proposal['type']).to eq('booking')
    Assistant::Executor.new(account: account, user: user, grant: grant, zone: zone).call('booking', proposal['payload'])
    expect(CaseMeeting.last).to have_attributes(appointment_type_id: type.id, booking_source: 'dali', contact_id: contact.id)
  end
end
