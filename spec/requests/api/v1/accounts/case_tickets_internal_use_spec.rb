# frozen_string_literal: true

require 'rails_helper'

# «Lo que necesita tu atención» (Resumen del negocio) no cuenta lo de uso interno: al
# abrir la lista desde ahí va con «Sin uso interno» y la lista y su aviso rojo dan el
# mismo número que el resumen.
RSpec.describe 'Case tickets: filtro de uso interno' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:own)     { Organization.create!(account: account, name: 'Nosotros', internal_use: true) }
  let(:client)  { Organization.create!(account: account, name: 'Cliente') }
  let(:api)     { "/api/v1/accounts/#{account.id}/case_tickets" }

  before do
    { 'Interno' => own, 'Cliente' => client, 'Sin organización' => nil }.each do |title, org|
      CaseTicket.create!(account: account, title: title, contact: contact, case_type: soporte, organization: org)
    end
  end

  def list(params = {})
    get api, params: params.merge(case_class: 'support'), headers: admin.create_new_auth_token
    response.parsed_body['case_tickets'].pluck('title')
  end

  it 'sin el parámetro trae todo' do
    expect(list).to contain_exactly('Interno', 'Cliente', 'Sin organización')
  end

  it 'exclude quita solo los de uso interno (los sin organización se quedan)' do
    expect(list(internal_use: 'exclude')).to contain_exactly('Cliente', 'Sin organización')
  end

  it 'only deja solo los de uso interno' do
    expect(list(internal_use: 'only')).to contain_exactly('Interno')
  end

  it 'el aviso rojo cuenta con el mismo filtro' do
    CaseTicket.where(account: account).update_all(sla_status: CaseTicket.sla_statuses[:overdue]) # rubocop:disable Rails/SkipsModelValidations
    get api, params: { case_class: 'support', internal_use: 'exclude' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['meta']['alert_count']).to eq(2)
  end
end
