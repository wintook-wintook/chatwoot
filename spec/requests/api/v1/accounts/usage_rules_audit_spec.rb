# frozen_string_literal: true

require 'rails_helper'

# Mi resumen › Reglas de uso: el vendedor («solo lo suyo») se ve a sí mismo; el administrador ve
# a todo el equipo. Las cifras salen de las reglas prendidas en Ajustes › Reglas de uso.
RSpec.describe 'Usage rules audit' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator, name: 'Ana') }
  let(:seller)  { create(:user, account: account, role: :agent, name: 'Beto') }
  let(:contact) { create(:contact, account: account) }
  let(:venta)   { CaseType.create!(account: account, name: 'Venta', color: '#3b82f6', case_class: 'commercial') }
  let(:api)     { "/api/v1/accounts/#{account.id}/usage_rules_audit" }

  before do
    role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: role)
    # Beto: una oportunidad sin siguiente paso y con el cierre vencido; una tarea vencida.
    CaseTicket.create!(account: account, title: 'Venta 1', contact: contact, case_type: venta, assignee: seller,
                       expected_close_at: 10.days.ago.to_date)
    with_step = CaseTicket.create!(account: account, title: 'Venta 2', contact: contact, case_type: venta, assignee: seller)
    CaseTask.create!(account: account, case_ticket: with_step, title: 'Llamar', assignee: seller, due_at: 3.days.ago)
  end

  def audit(user, params = {})
    get api, params: params, headers: user.create_new_auth_token
    response.parsed_body
  end

  it 'el vendedor solo ve su tarjeta' do
    body = audit(seller)
    expect(body['team_view']).to be(false)
    expect(body['people'].pluck('name')).to eq(['Beto'])
    rules = body['people'].first['rules']
    expect(rules['next_step']).to eq('total' => 2, 'failing' => 1)
    expect(rules['close_date']).to eq('total' => 1, 'failing' => 1)
    expect(rules['overdue_tasks']).to eq('total' => 1, 'failing' => 1)
  end

  it 'el administrador ve al equipo, el peor primero, y el resumen por regla' do
    body = audit(admin)
    expect(body['team_view']).to be(true)
    expect(body['people'].first['name']).to eq('Beto')
    expect(body['team']['next_step']).to include('failing' => 1, 'people_failing' => 1)
  end

  it 'una regla apagada no se revisa' do
    CaseSetting.for_account(account).update!(usage_rules: { overdue_tasks: { on: false } })
    expect(audit(seller)['people'].first['rules']).not_to have_key('overdue_tasks')
  end

  it '«Corregir» trae lo que no cumple; el vendedor no ve lo de otros' do
    get "#{api}/items", params: { rule: 'overdue_tasks' }, headers: seller.create_new_auth_token
    expect(response.parsed_body['items'].pluck('title')).to eq(['Llamar'])

    get "#{api}/items", params: { rule: 'overdue_tasks', user_id: admin.id }, headers: seller.create_new_auth_token
    expect(response.parsed_body['items']).to eq([])

    get "#{api}/items", params: { rule: 'next_step', user_id: seller.id }, headers: admin.create_new_auth_token
    expect(response.parsed_body['items'].pluck('title')).to eq(['Venta 1'])
  end
end
