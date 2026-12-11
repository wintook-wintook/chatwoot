# frozen_string_literal: true

require 'rails_helper'

# Un solo dueño de los avisos: la cita de un tipo con Agenda avanzada la avisa el tipo; el agente no manda los suyos.
RSpec.describe Motor2::AppointmentNotice do
  let(:account) { create(:account) }
  let(:type) { AppointmentType.create!(account: account, name: 'Consulta', minutes: 30) }

  def meeting(with_type) = instance_double(CaseMeeting, appointment_type: (type if with_type), account: account)

  it 'con tipo de cita y Agenda avanzada, el dueño es el tipo y el agente no programa nada' do
    allow(account).to receive(:capability?).with(:booking_pro).and_return(true)
    allow(Motor2::Config).to receive(:for)

    expect(described_class.type_owns?(meeting(true))).to be(true)
    described_class.schedule!(instance_double(ContactTracking), meeting(true))
    expect(Motor2::Config).not_to have_received(:for)
  end

  it 'sin tipo de cita, o sin Agenda avanzada, avisa el agente' do
    allow(account).to receive(:capability?).with(:booking_pro).and_return(false)
    expect(described_class.type_owns?(meeting(true))).to be(false)
    expect(described_class.type_owns?(meeting(false))).to be(false)
  end
end
