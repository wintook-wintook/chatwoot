# frozen_string_literal: true

require 'rails_helper'

# Plan-Agenda-Citas — los agentes con tipo de cita: sus citas salen del tipo; sin tipo, exactamente como antes.
RSpec.describe Booking::AgentSettings do
  let(:account) { create(:account) }
  let(:ana) { create(:user, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Visita de valuación', minutes: 45, modality: 'on_site', location: 'A domicilio',
                            customer_chooses: true).tap { |t| t.appointment_type_hosts.create!(user: ana) }
  end
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Vendedor', enabled: false, inbox_ids: [inbox.id],
                                           settings: { objective: 'appointment', appointment_minutes: '30', appointment_kind: 'llamada',
                                                       appointment_user_ids: [ana.id] } }, user: ana).save
  end

  it 'sin tipo, las citas del agente son las de siempre' do
    settings = Motor2::Config.new(agent).skill('appointments')
    expect(settings).to include('minutes' => 30, 'kind' => 'llamada')
    expect(settings).not_to have_key('appointment_type_id')
  end

  it 'con tipo: quién atiende, minutos, modalidad, lugar y elegir con quién salen del tipo' do
    Motor2::Functions::Form.new(account, { settings: { objective: 'appointment', appointment_type_id: type.id } }, user: ana, template: agent).save
    settings = Motor2::Config.new(agent.reload).skill('appointments')
    expect(settings).to include('user_ids' => [ana.id], 'minutes' => 45, 'kind' => 'visita', 'label' => 'Visita de valuación',
                                'location' => 'A domicilio', 'choose_host' => true, 'appointment_type_id' => type.id, 'on' => true)
  end

  it 'un tipo desactivado regresa al agente a sus campos' do
    agent.update!(motor2: agent.motor2.merge('booking' => { 'appointment_type_id' => type.id }))
    type.update!(active: false)
    expect(Motor2::Config.new(agent.reload).skill('appointments')).not_to have_key('appointment_type_id')
  end

  it 'el filtro deja solo los horarios que cumplen las reglas del tipo' do
    integration = UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@example.com', tokens: {})

    early = 10.minutes.from_now
    later = 3.days.from_now
    inner = instance_double(ContactTrackings::AvailabilitySlotService)
    allow(inner).to receive(:call).and_return([{ slot: early, end_time: early + 45.minutes, calendar_integration_id: integration.id },
                                               { slot: later, end_time: later + 45.minutes, calendar_integration_id: integration.id }], [])
    type.update!(rules: { 'min_notice_minutes' => 120 })
    expect(Booking::SlotFilter.new(type, inner).call(from: Time.current).pluck(:slot)).to eq([later])
  end

  it '«Traer las citas de mis agentes» crea el tipo con lo que tenía y se lo asigna' do
    agent
    names = Booking::Import.new(account).call
    expect(names).to eq(['Citas de Vendedor'])
    created = AppointmentType.find_by(account_id: account.id, name: 'Citas de Vendedor')
    expect(created).to have_attributes(minutes: 30, modality: 'call')
    expect(created.host_ids).to eq([ana.id])
    expect(agent.reload.motor2.dig('booking', 'appointment_type_id')).to eq(created.id)
    expect(Booking::Import.new(account).call).to be_empty # ya tiene tipo
  end

  it 'cómo ofrece la cita: la liga solo con el tipo público; si no, horarios' do
    save = lambda { |offer|
      answers = { objective: 'appointment', appointment_type_id: type.id, appointment_offer: offer }
      Motor2::Functions::Form.new(account, { settings: answers }, user: ana, template: agent).save
    }

    save.call('link')
    settings = Motor2::Config.new(agent.reload).skill('appointments')
    expect(settings).to include('offer' => 'slots') # el tipo no es público
    expect(settings).not_to have_key('booking_url')

    type.update!(public: true)
    expect(Motor2::Config.new(agent.reload).skill('appointments')).to include('offer' => 'link', 'booking_url' => end_with(type.public_path))
    save.call('both')
    expect(Motor2::Config.new(agent.reload).skill('appointments')).to include('offer' => 'both')
  end
end
