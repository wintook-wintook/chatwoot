# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 · C-OBLIG y C-DOCS-MES: calendario de obligaciones, avisos y documentos del cliente.
RSpec.describe Obligations::Calendar do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:accountant) { create(:user, account: account, role: :agent) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }
  let!(:contact) { create(:contact, account: account, name: 'Rosa Luna', organization: organization) }

  def presets(*keys) = Obligations::Presets.add!(account, keys).index_by(&:preset)

  it 'presets: se agregan una vez, con sus fechas' do
    types = presets('isr_iva', 'anual_pm', 'infonavit')
    expect(presets('isr_iva')).to be_empty
    expect(types['isr_iva'].due_on('2027-02')).to eq(Date.new(2027, 2, 17))
    expect(types['anual_pm'].due_in?('2027-03')).to be(true)
    expect(types['anual_pm'].due_in?('2027-04')).to be(false)
    expect(types['infonavit'].due_in?('2027-03')).to be(true)
    expect(types['infonavit'].due_in?('2027-02')).to be(false)
    expect(ObligationType.create!(account: account, name: 'DIOT', frequency: 'monthly', due_day: 31).due_on('2027-02'))
      .to eq(Date.new(2027, 2, 28))
  end

  it 'genera el mes sin duplicar, arma el tablero y marca hecha' do
    types = presets('isr_iva', 'anual_pm')
    types.each_value { |t| ObligationAssignment.create!(account: account, obligation_type: t, organization: organization, user: accountant) }
    calendar = described_class.new(account, today: Date.new(2026, 12, 20))
    2.times { calendar.generate!('2026-12') }
    expect(ClientObligation.where(account: account).count).to eq(1)

    board = calendar.board('2026-12')
    cell = board[:clients].sole[:cells][types['isr_iva'].id]
    expect(cell).to include(state: 'overdue', due_on: '2026-12-17')
    expect(board[:counts]).to eq('overdue' => 1)

    ClientObligation.find(cell[:id]).mark!('done', admin)
    expect(calendar.board('2026-12')[:clients].sole[:cells][types['isr_iva'].id]).to include(state: 'done', done_by: admin.name)
    expect(calendar.board('2026-12', user_id: admin.id)[:clients]).to be_empty
  end

  it 'avisa al responsable 3 días antes, una sola vez, y la tarea se cierra al marcarla hecha' do
    type = presets('isr_iva')['isr_iva']
    ObligationAssignment.create!(account: account, obligation_type: type, organization: organization, user: accountant)
    described_class.new(account).generate!('2026-12')
    expect(Obligations::Reminders.new(account, today: Date.new(2026, 12, 10)).call).to eq(0)
    expect(Obligations::Reminders.new(account, today: Date.new(2026, 12, 15)).call).to eq(1)
    expect(Obligations::Reminders.new(account, today: Date.new(2026, 12, 16)).call).to eq(0)
    row = ClientObligation.last
    expect(row.reminder_task).to have_attributes(assignee_id: accountant.id, organization_id: organization.id)
    expect(row.reminder_task.title).to include('Declaración mensual ISR e IVA', 'Abarrotes Luna')
    row.mark!('done', accountant)
    expect(row.reminder_task.reload).to be_done
  end

  it 'Dali contesta lo que vence pronto y sin la capacidad lo dice' do
    type = presets('isr_iva')['isr_iva']
    ObligationAssignment.create!(account: account, obligation_type: type, organization: organization, user: accountant)
    described_class.new(account).generate!(described_class.period_of(Date.current))
    tools = Assistant::Tools.new(account: account, user: admin, grant: Access::Grant.new(nil, nil), zone: Time.zone)
    result = tools.call('obligations_due', { 'days' => 60 })[:result]
    expect(result[:obligations].pluck(:client, :obligation)).to include(['Abarrotes Luna', 'Declaración mensual ISR e IVA'])

    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'obligations' => false } } })
    tools = Assistant::Tools.new(account: account.reload, user: admin, grant: Access::Grant.new(nil, nil), zone: Time.zone)
    expect(tools.call('obligations_due', {})[:result]).to include(available: false)
  end

  describe DocumentRequests::Generator do
    before { account.case_types.create!(name: 'Soporte', case_class: :support) }

    it 'cada mes pide los documentos en un caso con tareas del cliente, sin repetir' do
      DocumentRequest.create!(account: account, organization: organization, name: 'Estados de cuenta', day: 5)
      DocumentRequest.create!(account: account, organization: organization, name: 'Constancia de situación fiscal', frequency: 'once')

      cases = described_class.new(account).call('2026-12')
      ticket = cases.sole
      expect(ticket.contact_id).to eq(contact.id)
      expect(ticket.case_tasks.for_client.pluck(:title, :requires_file))
        .to contain_exactly(['Estados de cuenta', true], ['Constancia de situación fiscal', true])
      expect(described_class.new(account).call('2026-12')).to be_empty

      status = DocumentRequests::Status.new(account, now: Time.zone.local(2026, 12, 2)).call('2026-12').sole
      expect(status[:docs].pluck(:state)).to eq(%w[pending pending])

      next_month = described_class.new(account).call('2027-01').sole
      expect(next_month.case_tasks.pluck(:title)).to eq(['Estados de cuenta'])
      expect(next_month.case_tasks.first.due_at.to_date).to eq(Date.new(2027, 1, 5))
    end
  end
end
