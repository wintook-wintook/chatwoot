# frozen_string_literal: true

require 'rails_helper'

# 2026-12-15: el recordatorio de una cita con tipo lo decide el TIPO (si y cuándo: Booking::Reminder); el agente o la
# campaña lo manda con su texto. Antes, con Agenda avanzada, el agente apagaba el suyo y el tipo no mandaba ninguno.
RSpec.describe Motor2::AppointmentNotice do
  let(:account) { create(:account) }
  let(:type) { AppointmentType.create!(account: account, name: 'Consulta', minutes: 30, reminder: { on: true, hours_before: 5 }) }
  let(:tracking) { instance_double(ContactTracking, id: 7) }
  let(:starts) { 3.days.from_now.change(hour: 12) }

  def meeting(with_type, confirm: nil)
    instance_double(CaseMeeting, appointment_type: (type if with_type), account: account, id: 9, starts_at: starts,
                                 ends_at: starts + 30.minutes, confirmation_status: confirm)
  end

  # [[{ wait_until: … }, 'reminder' | 'no_show'], …]
  def jobs
    calls = []
    allow(Motor2::AppointmentNoticeJob).to receive(:set) do |at|
      Class.new { define_method(:perform_later) { |*args| calls << [at, args[2]] } }.new
    end
    calls
  end

  before { allow(described_class).to receive(:notice_on?).and_return(true) }

  it 'con tipo de cita: el recordatorio sale cuando dice el tipo (5 h antes), aunque haya Agenda avanzada' do
    allow(account).to receive(:capability?).with(:booking_pro).and_return(true)
    calls = jobs
    described_class.schedule!(tracking, meeting(true))
    expect(calls).to eq([[{ wait_until: starts - 5.hours }, 'reminder']]) # el «si falta» es del tipo (Agenda avanzada)
  end

  it 'si el tipo no tiene recordatorio, o ya pide confirmar, el agente no manda otro' do
    allow(account).to receive(:capability?).with(:booking_pro).and_return(false)
    calls = jobs
    described_class.schedule!(tracking, meeting(true, confirm: 'pending'))
    type.update!(reminder: { on: false })
    described_class.schedule!(tracking, meeting(true))
    expect(calls.map(&:last)).to eq(%w[no_show no_show])
  end

  it 'sin tipo de cita, como antes: un día antes, con la casilla del agente' do
    allow(account).to receive(:capability?).with(:booking_pro).and_return(false)
    calls = jobs
    described_class.schedule!(tracking, meeting(false))
    expect(calls.first).to eq([{ wait_until: starts - 24.hours }, 'reminder'])
  end
end
