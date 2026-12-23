require 'rails_helper'

# docs/soporte_eficiente_plan.md F5: «no le cobró», «el saldo está mal».
RSpec.describe Support::Checks::Rules::Collections do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:wa) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
  let(:contact) { create(:contact, account: account, name: 'Laura', phone_number: '+528112345678') }
  let(:customer) { account.receivable_customers.create!(external_key: 'C-1', name: 'Grúas del Norte', contact: contact, link_status: 'linked') }
  let(:settings) { { 'outreach_on' => true, 'templates' => { 'overdue_30' => 'sample_shipping_confirmation' } } }

  def agent(**extra)
    Motor2::Functions::Form.new(account, { kind: 'collections', name: 'Cobranza', enabled: true, settings: settings.merge(extra.stringify_keys),
                                           channel: { inbox_id: wa.id } }, user: admin).save
  end

  def invoice(folio: 'A-1', due_on: 20.days.ago.to_date, on: customer, **attrs)
    on.receivables.create!(account: account, folio: folio, due_on: due_on, balance: 15_000, total: 15_000, **attrs)
  end

  def check(user = admin, **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**)
  end

  def codes(**) = check(**).findings.map { |item| item.code.delete_prefix('rules.collections.') }

  def imported(at = 1.day.ago) = account.receivable_imports.create!(source: 'upload', created_at: at)

  it 'sin agente ni cartera lo dice; apagado o sin plantilla también; un corte viejo avisa' do
    expect(codes).to eq(%w[no_portfolio no_agent])
    imported(20.days.ago)
    agent(outreach_on: false)
    report = check
    expect(report.problem_codes).to include('rules.collections.off', 'rules.collections.import', 'rules.collections.stages_without_template')
  end

  it 'a cuántos les toca hoy y por qué no a los demás, sin mandar nada' do
    imported
    agent
    invoice
    busy = account.receivable_customers.create!(external_key: 'C-2', name: 'Otro', link_status: 'linked',
                                                contact: create(:contact, account: account, phone_number: '+528100000000'))
    invoice(folio: 'B-1', due_on: 40.days.ago.to_date, on: busy)
    account.receivable_customers.create!(external_key: 'C-3', name: 'Suelto').then { |loose| invoice(folio: 'C-9', on: loose) }

    report = nil
    expect { report = check }.not_to change(ContactTracking, :count)
    expect(report.findings.map(&:title)).to include('De 2 clientes con saldo, hoy le toca recordatorio a 1', 'Sin plantilla para su etapa: 1')
    expect(report.problem_codes).to include('rules.collections.pending_link')
  end

  describe 'un cliente' do
    before { agent && imported }

    it 'le toca hoy; con promesa, recién contactado o por ligar dice por qué no' do
      invoice
      expect(codes(customer: 'grúas del norte')).to eq(%w[balance turn])

      customer.payment_promises.create!(account: account, promised_on: 3.days.from_now.to_date, amount: 100, status: 'pending')
      expect(check(customer: 'Grúas').findings.last).to have_attributes(code: 'rules.collections.skipped_promise', detail: include('Prometió pagar'))

      customer.payment_promises.delete_all
      customer.update!(last_contacted_at: 2.days.ago)
      expect(check(customer: 'C-1').findings.find { |item| item.code.end_with?('not_due') }.detail).to include('cada 7 días')

      customer.update!(link_status: 'pending')
      expect(codes(customer: 'C-1')).to include('not_linked')
    end

    it 'el saldo sale del corte; «ya pagué» y lo que nació en el sistema no se cierran igual' do
      invoice(claimed_at: 1.day.ago)
      invoice(folio: 'H-1', source: Quotes::MilestoneReceivable::SOURCE)
      customer.payment_claims.create!(account: account, status: 'pending')

      report = check(customer: 'Grúas del Norte')
      expect(report.findings.first).to have_attributes(title: 'Debe $30,000.00 MXN en 2 facturas', detail: include('Sale de tu corte del'))
      expect(report.problem_codes).to include('rules.collections.claimed', 'rules.collections.own')
    end
  end

  it 'es solo de Administradores y no inventa un cliente' do
    expect { check(create(:user, account: account, role: :agent)) }.to raise_error(ArgumentError, /Administrador/)
    expect { check(customer: 'Nadie') }.to raise_error(ArgumentError, /No encontré/)
  end
end
