# frozen_string_literal: true

require 'rails_helper'

# 2026-12-15: la casilla «Recordatorio [N] h antes» del tipo de cita se guardaba y nadie la usaba.
RSpec.describe Booking::Reminder do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, name: 'Mario López') }
  let(:type) { AppointmentType.create!(account: account, name: 'Consulta', minutes: 30, reminder: { on: true, hours_before: 24 }) }
  let(:meeting) do
    CaseMeeting.create!(account: account, contact: contact, title: 'Consulta', appointment_type: type,
                        starts_at: 3.days.from_now.change(hour: 12), ends_at: 3.days.from_now.change(hour: 13))
  end

  it 'una cita de la página de reservas o de la Agenda programa el recordatorio del tipo y lo manda' do
    meeting.update_columns(booking_source: 'public') # rubocop:disable Rails/SkipsModelValidations
    expect { Booking::AfterBooking.new(meeting).call }.to have_enqueued_job(Booking::ReminderJob)
    allow(Booking::Notify).to receive(:new).and_return(instance_double(Booking::Notify, deliver: :email))
    Booking::ReminderJob.perform_now(meeting.id, meeting.starts_at.iso8601)
    expect(Booking::Notify).to have_received(:new).with(meeting)
  end

  it 'la que agendó un agente o una campaña la programa su agente (no se manda dos veces)' do
    meeting.update_columns(booking_source: 'agent') # rubocop:disable Rails/SkipsModelValidations
    expect { Booking::AfterBooking.new(meeting).call }.not_to have_enqueued_job(Booking::ReminderJob)
  end

  it 'sin recordatorio en el tipo, o si ya se le pide confirmar, no hay recordatorio' do
    expect(described_class.at(meeting)).to eq(meeting.starts_at - 24.hours)
    meeting.update_columns(confirmation_status: 'pending') # rubocop:disable Rails/SkipsModelValidations
    expect(described_class.at(meeting)).to be_nil
    meeting.update_columns(confirmation_status: nil) # rubocop:disable Rails/SkipsModelValidations
    type.update!(reminder: { on: false })
    expect(described_class.at(meeting.reload)).to be_nil
  end
end
