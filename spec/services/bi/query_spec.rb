# frozen_string_literal: true

require 'rails_helper'

# Tablero de control (BI0) — la consulta: los mismos números que los informes, con los permisos de quien pregunta.
RSpec.describe Bi::Query do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator, name: 'Dueña') }
  let(:ana)     { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:luis)    { create(:user, account: account, role: :agent, name: 'Luis') }
  let(:organization) { Organization.create!(account: account, name: 'Acme') }
  let(:contact) { create(:contact, account: account, organization_id: organization.id) }
  let(:venta)   { CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial) }

  def ctx(user) = Bi::Context.for(account, user)

  def run(user, spec, opts = {}) = described_class.new(ctx(user), spec).run(**opts)

  def deal(user, amount, outcome: nil, at: nil)
    ticket = CaseTicket.create!(account: account, title: "Trato #{amount}", contact: contact, case_type: venta, assignee: user)
    ticket.update_columns(amount: amount, currency: 'MXN') # rubocop:disable Rails/SkipsModelValidations
    ticket.update_columns(outcome: CaseTicket.outcomes[outcome], outcome_at: at, status: CaseTicket.statuses[:closed]) if outcome # rubocop:disable Rails/SkipsModelValidations
    ticket
  end

  def with_level(user, area, level)
    role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
    role.update!(areas: role.areas.merge(area => level), actions: role.actions.merge('see_amounts' => true))
    account.account_users.find_by(user: user).update!(access_role: role)
  end

  before do
    travel_to(Time.zone.local(2026, 11, 15, 12))
    deal(ana, 100_000, outcome: :won, at: Time.zone.local(2026, 11, 3))
    deal(luis, 40_000, outcome: :won, at: Time.zone.local(2026, 11, 5))
    deal(luis, 10_000, outcome: :lost, at: Time.zone.local(2026, 10, 6))
    deal(ana, 30_000, outcome: :won, at: Time.zone.local(2026, 10, 10))
    SalesBudgetLine.create!(account: account, user: ana, period: Date.new(2026, 11, 1), amount: 200_000)
  end

  it 'lo ganado es el mismo número que el Presupuesto (Sales::Actuals), con su comparativo a la misma altura y su meta' do
    result = run(admin, 'metric' => 'sales.won_amount', 'period' => 'this_month', 'dimension' => 'seller')

    expect(result['value']).to eq(140_000.0)
    expect(result['currency']).to eq('MXN')
    expect(result['goal']).to eq(200_000.0)
    expect(result.dig('compare', 'value')).to eq(30_000.0) # del 1 al 15 de octubre
    expect(result['breakdown'].pluck('label', 'value')).to eq([['Ana', 100_000.0], ['Luis', 40_000.0]])
    expect(result.dig('how', 'formula')).to be_present
  end

  it 'con «solo lo suyo» el vendedor ve lo suyo aunque pida a otro' do
    with_level(luis, 'sales', 'own')

    result = run(luis, 'metric' => 'sales.won_amount', 'period' => 'this_month', 'filters' => { 'seller_id' => ana.id })

    expect(result['value']).to eq(40_000.0)
    expect(result.dig('how', 'scope')).to eq(I18n.t('bi.how.own'))
  end

  it 'la tendencia trae 12 periodos y la tasa de cierre usa la regla de Insights' do
    result = run(admin, { 'metric' => 'sales.win_rate', 'period' => 'last_month' }, series: true)

    expect(result['value']).to eq(50.0)
    expect(result['series'].size).to eq(12)
  end

  it 'sin «ver montos» las métricas de dinero no existen y sin Cobranza de Administrador tampoco' do
    with_level(luis, 'sales', 'all')
    role = account.account_users.find_by(user: luis).access_role
    role.update!(actions: role.actions.merge('see_amounts' => false))

    expect { run(luis, 'metric' => 'sales.won_amount') }.to raise_error(Bi::Query::Denied)
    expect { run(luis, 'metric' => 'collections.overdue_amount') }.to raise_error(Bi::Query::Denied)
    expect(run(luis, 'metric' => 'sales.won_deals', 'period' => 'this_month')['value']).to eq(2.0)
  end

  it 'una métrica que no está en el catálogo no se calcula' do
    expect { run(admin, 'metric' => 'select * from users') }.to raise_error(Bi::Query::Unknown)
  end

  it 'la lista del «quién»: clientes que dejaron de comprar (2+ compras y la última hace más de 60 días)' do
    other = Organization.create!(account: account, name: 'Beta')
    person = create(:contact, account: account, organization_id: other.id)
    2.times do |i|
      t = CaseTicket.create!(account: account, title: "Beta #{i}", contact: person, organization: other, case_type: venta, assignee: ana)
      t.update_columns(amount: 5000, currency: 'MXN', outcome: CaseTicket.outcomes[:won], outcome_at: Time.zone.local(2026, 7, 1 + i), # rubocop:disable Rails/SkipsModelValidations
                       status: CaseTicket.statuses[:closed])
    end

    result = run(admin, { 'metric' => 'clients.lapsed' }, rows: true)

    expect(result['value']).to eq(1.0)
    expect(result['rows'].first).to include('label' => 'Beta', 'value' => 10_000.0)
  end

  it 'las de foto comparan contra la foto diaria' do
    BiSnapshot.create!(account: account, metric: 'tasks.overdue', taken_on: Date.new(2026, 10, 15), data: { 'value' => 4 })
    CaseTask.create!(account: account, title: 'Vencida', assignee: ana, due_at: 3.days.ago, requester: admin)

    result = run(admin, 'metric' => 'tasks.overdue', 'compare' => 'previous')

    expect(result['value']).to eq(1.0)
    expect(result.dig('compare', 'value')).to eq(4)
    expect(result.dig('compare', 'change_pct')).to eq(-75.0)
  end

  it 'el catálogo encuentra la métrica por sus palabras' do
    expect(Bi::Catalog.search('¿cuánto vendimos?', ctx(admin)).first.key).to eq('sales.won_amount')
    expect(Bi::Catalog.search('quién me debe', ctx(admin)).map(&:key)).to include('collections.overdue_customers')
  end

  it 'lo guardado en Redis es por idioma (las etiquetas ya van traducidas)' do
    es = I18n.with_locale(:es) { ctx(admin).cache_key }
    en = I18n.with_locale(:en) { ctx(admin).cache_key }
    expect(es).not_to eq(en)
  end
end
