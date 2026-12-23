require 'rails_helper'

# docs/agente_soporte_plan.md F12: «Soluciones» del Centro de ayuda de Dali.
RSpec.describe 'Api::V1::Accounts::PortalSupportSolutions (soluciones que aprendió Dali)', type: :request do
  let(:kontrolya) { create(:account) }
  let(:admin) { create(:user, account: kontrolya, role: :administrator, name: 'Ana Soporte') }
  let(:agent) { create(:user, account: kontrolya, role: :agent) }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] }) }
  let(:url) { "/api/v1/accounts/#{kontrolya.id}/portals/#{portal.slug}/support_solutions" }
  let(:company) { create(:account, name: 'Acme') }
  let!(:written) do
    session = SupportSession.open!(account: company, user: create(:user, account: company), problem: 'no me llegan los correos')
    session.record!(Support::Report.new(check: 'channel',
                                        findings: [Support::Finding.new(code: 'channel.email.imap_auth',
                                                                        status: 'fail', title: 'x')]))
    session.resolve!(note: 'Cambié la contraseña de aplicación de Gmail')
    session.solution
  end
  let!(:failing) do
    SupportSolution.create!(topic: 'channel', codes: ['channel.x'], signature: 'channel|channel.x', title: 'Reconecta', steps: 'Paso',
                            status: 'review', worked_count: 1, failed_count: 3)
  end

  it 'lista por revisar con el problema que contó y cuenta cada estado' do
    get url, headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['meta']['counts']).to include('pending' => 1, 'review' => 1)
    expect(body['payload'].first).to include('id' => written.id, 'source' => 'written', 'problem' => 'no me llegan los correos',
                                             'steps' => 'Cambié la contraseña de aplicación de Gmail', 'codes' => ['channel.email.imap_auth'])
  end

  it 'aprueba con el texto corregido, corrige una aprobada y descarta' do
    patch "#{url}/#{written.id}", params: { decision: 'approve', title: 'Contraseña de aplicación', steps: 'Usa una contraseña de aplicación' },
                                  headers: admin.create_new_auth_token, as: :json
    expect(written.reload).to have_attributes(status: 'approved', title: 'Contraseña de aplicación', reviewed_by: admin)

    patch "#{url}/#{written.id}", params: { decision: 'save', steps: 'Nuevo texto' }, headers: admin.create_new_auth_token, as: :json
    expect(written.reload).to have_attributes(status: 'approved', steps: 'Nuevo texto')

    patch "#{url}/#{failing.id}", params: { decision: 'save', steps: 'x' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    patch "#{url}/#{failing.id}", params: { decision: 'discard' }, headers: admin.create_new_auth_token, as: :json
    expect(failing.reload.status).to eq('discarded')
  end

  it 'solo un administrador y solo en el portal de Dali' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    other = create(:portal, slug: 'otro', account: kontrolya, config: { allowed_locales: %w[es] })
    get "/api/v1/accounts/#{kontrolya.id}/portals/#{other.slug}/support_solutions", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'F21: la vista «Arreglos» muestra la bitácora de lo que Dali arregló con botón' do
    person = create(:user, account: company, name: 'Luis Acme')
    SupportFixLog.create!(account: company, user: person, fix_key: 'enable_csat', finding_code: 'rules.surveys.csat_off',
                          params: { 'inbox_id' => 1 }, before: { 'csat_survey_enabled' => false }, after: { 'csat_survey_enabled' => true })

    get url, params: { view: 'fixes' }, headers: admin.create_new_auth_token
    body = response.parsed_body
    expect(body['meta']).to include('view' => 'fixes', 'total' => 1)
    expect(body['meta']['counts']).to include('fixes' => 1)
    expect(body['payload'].first).to include('fix_key' => 'enable_csat', 'user' => 'Luis Acme', 'account' => 'Acme',
                                             'before' => { 'csat_survey_enabled' => false }, 'undone_at' => nil)

    get url, params: { view: 'fixes' }, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
  end
end
