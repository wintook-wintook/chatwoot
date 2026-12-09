# frozen_string_literal: true

require 'rails_helper'

# «Atención a clientes» con «Agenda con un tipo de cita» (2026-12-09): un solo tipo para todo el agente; quién atiende
# y cuánto dura salen del tipo (sin personas en las áreas) y «Cómo le ofrece la cita»: horarios, la liga o ambas.
RSpec.describe Motor2::Functions::Customers do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana Agenda') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Visita técnica', minutes: 90, modality: 'on_site', public: true)
                   .tap { |t| t.appointment_type_hosts.create!(user: ana) }
  end
  let(:support_visit) { { 'support' => { 'on' => true, 'action' => 'visit' } } }

  def save_agent(answers, template: nil)
    Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Clientes', enabled: true, inbox_ids: [inbox.id], settings: answers },
                                user: admin, template: template).save
  end

  def with_type(answers, offer = 'slots') = answers.merge('appointment_type_id' => type.id, 'appointment_offer' => offer)

  def skills_for(agent)
    runner = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: Motor2::State.new, conversation: conversation,
                                                                  history: [{ role: 'user', content: 'hola' }])
    Motor2::Skills.for(runner).tap { |list| runner.instance_variable_set(:@skills, list) }
  end

  def skill(list, key) = list.find { |s| s.key == key }

  before { UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@example.com', tokens: {}) }

  it 'sin tipo y sin personas en el área, no agenda (como antes)' do
    agent = save_agent({ 'areas' => support_visit })
    expect(Motor2::Config.new(agent).skill('appointments')).to include('on' => false)
  end

  it 'con tipo, la visita técnica, la demo y las citas de servicio agendan con quien atiende el tipo' do
    agent = save_agent(with_type('areas' => support_visit))
    expect(Motor2::Config.new(agent).skill('appointments'))
      .to include('on' => true, 'user_ids' => [ana.id], 'minutes' => 90, 'kind' => 'visita', 'appointment_type_id' => type.id)

    save_agent(with_type('areas' => { 'sales' => { 'on' => true, 'demo' => 'appointment' } }), template: agent)
    expect(Motor2::Config.new(agent.reload).skill('appointments')).to include('on' => true, 'user_ids' => [ana.id])

    save_agent(with_type('areas' => { 'sales' => { 'on' => true, 'booking' => 'appointment' } }), template: agent)
    expect(Motor2::Config.new(agent.reload).skill('appointments')).to include('on' => true, 'services' => true, 'user_ids' => [ana.id])
  end

  it 'con «ambas»: horarios en el chat y la liga en las indicaciones' do
    list = skills_for(save_agent(with_type({ 'areas' => support_visit }, 'both')))
    appointments = skill(list, 'appointments')
    expect(appointments.tools.map { |t| t.dig(:function, :name) }).to include('ver_horarios', 'agendar_cita')
    expect(appointments.instructions).to include('LIGA DE RESERVAS', type.public_path)
    areas = skill(list, 'areas')
    allow(areas).to receive(:area_key).and_return('support')
    expect(areas.send(:support_action)).to include('ver_horarios')
  end

  describe 'solo la liga' do
    let(:agent) { save_agent(with_type({ 'areas' => support_visit, 'goal' => 'appointment' }, 'link')) }
    let(:list) { skills_for(agent) }

    it 'no ofrece horarios: manda la liga, también en la visita técnica y en la invitación de la meta' do
      appointments = skill(list, 'appointments')
      expect(appointments.tools.map { |t| t.dig(:function, :name) }).not_to include('ver_horarios', 'agendar_cita')
      expect(appointments.instructions).to include('NO le des horarios', type.public_path)

      areas = skill(list, 'areas')
      allow(areas).to receive(:now).and_return('area' => 'support', 'severidad' => 2)
      expect(areas.send(:support_note)).to include('LIGA DE RESERVAS', 'no le des horarios')
      expect(areas.send(:support_note)).not_to include('ver_horarios')
      expect(skill(list, 'goal').send(:invite)).to eq('¿Te paso la liga para que elijas tu horario?')
    end

    it 'sin solución en las fuentes, Soporte ofrece la visita (con la liga), no lo pasa con un asesor' do
      areas = skill(list, 'areas')
      allow(areas).to receive(:area_key).and_return('support')
      expect(areas.send(:support_action)).to include('visita técnica', 'LIGA DE RESERVAS')
      expect(areas.send(:support_action)).not_to include('canalizar')
      expect(areas.send(:escalate_text)).to eq('para agendarte una visita técnica')
    end

    it 'si ya reservó por la liga, la meta está lograda y la memoria lo dice' do
      CaseMeeting.create!(account: account, contact: contact, organizer: ana, appointment_type_id: type.id, booking_source: 'public',
                          title: 'Visita técnica', starts_at: 2.days.from_now, ends_at: 2.days.from_now + 90.minutes)
      expect(skill(list, 'appointments').memory).to include('YA RESERVÓ POR LA LIGA')
      expect(skill(list, 'goal').send(:appointment_booked?)).to be(true)
    end
  end

  describe 'entrada al taller' do
    before do
      account.enable_features!('case_work_order')
      Workshop::Setup.new(account, presets: %w[vehicle]).call
    end

    it 'con tipo, agenda la entrada sin personas en el paso «Taller» y con «solo la liga» la manda' do
      agent = save_agent(with_type({ 'areas' => { 'support' => { 'on' => true } }, 'workshop' => { 'booking' => true } }, 'link'))
      expect(Motor2::Config.new(agent).skill('appointments')).to include('on' => true, 'user_ids' => [ana.id])
      workshop = skill(skills_for(agent), 'workshop')
      expect(workshop.instructions).to include('mándale la liga de reservas')
      expect(workshop.send(:entry_next_step)).to include('LIGA DE RESERVAS')
    end
  end
end
