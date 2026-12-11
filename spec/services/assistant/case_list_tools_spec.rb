# frozen_string_literal: true

require 'rails_helper'

# Dali — los casos abiertos (list_cases): cuántos, por clase y el más viejo; solo los que la persona puede ver.
RSpec.describe Assistant::CaseListTools do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:support) { account.case_types.create!(name: 'Soporte', case_class: :support) }
  let(:sales) { account.case_types.create!(name: 'Ventas', case_class: :commercial) }

  def tools(user = admin) = Assistant::Tools.new(account: account, user: user, grant: Access::Grant.new(nil, nil), zone: Time.zone)

  def ticket(type, title, ago, **attrs)
    CaseTicket.create!(account: account, contact: contact, case_type: type, title: title, **attrs).tap { |t| t.update_columns(created_at: ago.ago) } # rubocop:disable Rails/SkipsModelValidations
  end

  before do
    ticket(support, 'No sale el reporte', 40.days)
    ticket(sales, 'Cotización de equipo', 3.days, assignee_id: seller.id)
    ticket(support, 'Ya quedó', 60.days).update_columns(status: CaseTicket.statuses[:closed]) # rubocop:disable Rails/SkipsModelValidations
  end

  it 'cuenta solo los abiertos, por clase, y el más viejo primero' do
    result = tools.call('list_cases', {})[:result]
    expect(result[:total]).to eq(2)
    expect(result[:by_class]).to eq('support' => 1, 'commercial' => 1)
    expect(result[:cases].first).to include(title: 'No sale el reporte', days_open: 40)
  end

  it 'filtra por clase y por persona' do
    expect(tools.call('list_cases', { 'case_class' => 'commercial' })[:result][:cases].pluck(:title)).to eq(['Cotización de equipo'])
    expect(tools(seller).call('list_cases', { 'whose' => 'mine' })[:result][:total]).to eq(1)
  end
end
