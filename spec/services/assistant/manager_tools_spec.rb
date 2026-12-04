# frozen_string_literal: true

require 'rails_helper'

# Dali — lo que pregunta quien dirige: cómo va el negocio, el equipo, la cobranza y los contratos.
RSpec.describe Assistant::ManagerTools do
  let(:account) { create(:account, locale: 'es') }
  let(:admin_user) { create(:user, account: account, role: :administrator, name: 'Ana Dueña') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Luis Ventas') }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }

  def tools_for(user)
    grant = account.account_users.find_by(user: user).access_grant
    Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
  end

  def call(user, name, args = {}) = tools_for(user).call(name, args)[:result]

  it 'business_summary: Mi negocio con lo que necesita atención, para quien ve Mi negocio' do
    result = call(admin_user, 'business_summary', { 'period' => 'month' })
    expect(result).to include(:attention, :people, :period, :compared_with)
    expect(result[:page]).to eq('Inicio › Mi negocio')

    allow(CaseSetting).to receive(:for_account).and_return(instance_double(CaseSetting, business_summary_visible_to?: false))
    expect(call(seller, 'business_summary')).to include(available: false)
  end

  it 'team_status: por persona, lo vencido primero' do
    ticket = CaseTicket.create!(account: account, title: 'Falla', contact: contact, assignee: seller)
    ticket.case_tasks.create!(account: account, title: 'Vencida', assignee: seller, due_at: 2.days.ago)
    ticket.case_tasks.create!(account: account, title: 'Hoy', assignee: seller, due_at: Time.current.end_of_day)
    admin_user
    people = call(admin_user, 'team_status')[:people]
    expect(people.first).to include(name: 'Luis Ventas', overdue_tasks: 1, due_today: 1, open_cases: 1, reports_today: 0)
  end

  it 'collections_status: lo que nos deben y los más vencidos, solo para administradores' do
    customer = account.receivable_customers.create!(external_key: 'clave:C-1', name: 'Grúas del Norte', contact: contact,
                                                    link_status: 'linked')
    customer.receivables.create!(account: account, folio: 'A-1', due_on: 10.days.ago.to_date, balance: 5000, total: 5000)
    customer.payment_promises.create!(account: account, promised_on: Time.zone.today, amount: 2000)

    result = call(admin_user, 'collections_status')
    expect(result[:totals]).to eq('MXN' => 5000.0)
    expect(result[:most_overdue].first).to include(customer: 'Grúas del Norte', overdue_balance: 5000.0)
    expect(result[:promises_due].first).to include(customer: 'Grúas del Norte', overdue: false)
    expect(call(seller, 'collections_status')).to include(available: false)
  end

  it 'contracts_due: los que vencen en los próximos días' do
    type = account.contract_types.create!(name: 'Póliza', default_term_months: 12)
    account.contracts.create!(contact: contact, contract_type: type, title: 'Póliza 2026', price: 1200,
                              starts_on: 11.months.ago.to_date, term_months: 12)
    result = call(admin_user, 'contracts_due', { 'days' => 60 })
    expect(result[:ending].pluck(:title)).to include('Póliza 2026')
    expect(result[:ending].first).to include(client: 'Mario Duarte', price: 1200.0)
  end

  it 'en qué ayuda depende del rol' do
    grant = account.account_users.find_by(user: admin_user).access_grant
    caps = I18n.with_locale(:es) { Assistant::Capabilities.for(grant, account: account, user: admin_user) }
    expect(caps[:role]).to eq('Administrador')
    expect(caps[:lines].join).to include('Cobranza', 'Cómo va el negocio', 'Tu equipo completo', 'Contratos')
  end

  it 'el «+» (plática nueva) y los botones rápidos traen lo de quien dirige según el rol' do
    admin_grant = account.account_users.find_by(user: admin_user).access_grant
    keys = Assistant::Capabilities.shortcuts(admin_grant, account: account, user: admin_user).pluck(:key)
    # El análisis sale aunque su IA esté apagada (al pedirlo, Dali dice dónde prenderla).
    expect(keys.first(7)).to eq(%w[today route_sales business analysis team collections contracts])
    expect(I18n.with_locale(:es) { Assistant::Capabilities.starters(admin_grant, account: account, user: admin_user) })
      .to include('¿De qué se quejan los clientes esta semana?')
    expect(I18n.with_locale(:es) { Assistant::Capabilities.starters(admin_grant, account: account, user: admin_user) })
      .to include('¿Qué necesita mi atención hoy?')

    allow(CaseSetting).to receive(:for_account).and_return(instance_double(CaseSetting, business_summary_visible_to?: false))
    seller_grant = account.account_users.find_by(user: seller).access_grant
    expect(Assistant::Capabilities.shortcuts(seller_grant, account: account, user: seller).pluck(:key)).not_to include('collections', 'business')
  end
end
