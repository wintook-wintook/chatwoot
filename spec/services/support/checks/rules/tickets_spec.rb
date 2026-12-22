require 'rails_helper'

# docs/agente_soporte_plan.md F18 (Tickets): «el caso no se asignó», «no me avisó del vencimiento».
RSpec.describe Support::Checks::Rules::Tickets do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Sofía') }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:ventas) { CaseType.create!(account: account, name: 'Ventas', color: '#64748b') }
  let(:contact) { create(:contact, account: account) }
  let(:ticket) { CaseTicket.create!(account: account, title: 'No imprime', contact: contact, case_type: soporte, priority: :high) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def codes(report) = report.findings.map(&:code)
  def rule!(name, actions, conditions = []) = CaseRule.create!(account: account, name: name, actions: actions, conditions: conditions)

  it 'sin reglas que asignen ni vencimiento: lo dice con dónde se arregla' do
    ticket.update_columns(resolution_time_target: nil) # rubocop:disable Rails/SkipsModelValidations
    expect(codes(check.call(ticket: ticket.id.to_s))).to eq(%w[rules.tickets.no_assign_rules rules.tickets.no_due])
  end

  it 'un caso de una clase sin SLA (Oportunidad) no se marca vencido ni avisa' do
    ventas.update!(case_class: :commercial)
    deal = CaseTicket.create!(account: account, title: 'Cotizar', contact: contact, case_type: ventas, assignee: admin)
    expect(codes(check.call(ticket: deal.id.to_s))).to eq(%w[rules.tickets.assigned rules.tickets.no_sla_class])
  end

  it 'la regla que no aplicó (con la condición en palabras) y la que asigna a alguien que ya no existe' do
    rule!('Ventas a Sofía', [{ 'type' => 'assign_agent', 'value' => 'Sofía' }],
          [{ 'field' => 'case_type', 'operator' => 'eq', 'value' => ventas.id }])
    rule!('A Pedro', [{ 'type' => 'assign_agent', 'value' => 'Pedro' }])

    report = check.call(ticket: ticket.id.to_s)
    expect(report.findings.first).to have_attributes(code: 'rules.tickets.rule_not_matched',
                                                     detail: 'Pide que el tipo sea «Ventas» y este caso tiene «Soporte».')
    expect(report.findings.second).to have_attributes(code: 'rules.tickets.rule_target_missing', detail: 'la persona «Pedro»')
  end

  it 'responsable fijo del contacto, ya asignado, y el aviso al vencer' do
    ticket.update_columns(assignee_id: nil) # rubocop:disable Rails/SkipsModelValidations
    contact.update!(owner_id: admin.id)
    expect(codes(check.call(ticket: ticket.id.to_s))).to include('rules.tickets.owner')

    ticket.update!(assignee: admin, due_at: 2.days.from_now)
    expect(codes(check.call(ticket: ticket.id.to_s))).to eq(%w[rules.tickets.assigned rules.tickets.due rules.tickets.no_overdue_notice])

    rule!('Avisar vencidos', [{ 'type' => 'notify_agent', 'value' => 'Sofía' }],
          [{ 'field' => 'sla_status', 'operator' => 'eq', 'value' => 'overdue' }])
    expect(check.call(ticket: ticket.id.to_s).findings.last.title).to eq('Al vencer avisa la regla «Avisar vencidos»')
  end

  it 'un caso que no existe' do
    expect { check.call(ticket: '999999') }.to raise_error(ArgumentError, /número o folio/)
  end
end
