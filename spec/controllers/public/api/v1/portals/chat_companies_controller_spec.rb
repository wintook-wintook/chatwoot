require 'rails_helper'

# docs/soporte_eficiente_plan.md F1: de qué empresa se habla en el chat de Dali y cómo se cambia sin perder la plática.
RSpec.describe 'Centro de ayuda · empresa del chat', type: :request do
  let(:dali) { create(:account) }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: dali, config: { allowed_locales: %w[es], community: { chat: true } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Ana') }
  let(:url) { "/hc/#{portal.slug}/chat" }
  let(:sent) { [] }

  before do
    create(:account_user, account: beta, user: user, role: :agent)
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
      sent << body.deep_dup
      { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => "Respuesta #{sent.size}" } }] }
    end
    cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
  end

  def ask!(text)
    post "#{url}/messages", params: { question: text }
    response.parsed_body['message']
  end

  def choose!(account) = post("#{url}/company", params: { account_id: account.id })

  def seen = sent.last[:messages].pluck(:content).join("\n")

  it 'dice sus empresas con su rol y la elegida; ninguna si aún no elige' do
    get url
    company = response.parsed_body['company']
    expect(company['current']).to be_nil
    expect(company['options'].pluck('name')).to eq(%w[Acme Beta])
    expect(company['options'].pluck('role').uniq.size).to eq(2)

    choose!(beta)
    expect(response.parsed_body.dig('company', 'current')).to eq(beta.id)
    get url
    expect(response.parsed_body.dig('company', 'current')).to eq(beta.id)
  end

  it 'con una sola empresa, es esa' do
    user.account_users.find_by(account: beta).destroy!
    get url
    expect(response.parsed_body['company']).to include('current' => acme.id)
  end

  describe 'al cambiar de empresa a media plática' do
    before do
      allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
        sent << body.deep_dup
        { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => "Secreto #{sent.size}" } }] }
      end
      choose!(acme)
      ask!('¿cuáles son mis canales?')
    end

    it 'suelta la revisión abierta y la pregunta en espera, en la misma plática' do
      PortalChat.last.update!(support_session: SupportSession.open!(account: acme, user: user, problem: 'x', source: 'portal'),
                              support_problem: 'algo en espera')
      choose!(beta)
      expect(PortalChat.last).to have_attributes(support_account_id: beta.id, support_session_id: nil, support_problem: nil)
      expect(ask!('¿y aquí?')).to include('company_id' => beta.id, 'company_name' => 'Beta')
      expect(PortalChat.count).to eq(1)
    end

    it 'el modelo no lee lo contestado de la otra; solo sabe qué había preguntado, y solo al llegar' do
      choose!(beta)
      ask!('¿y aquí?')
      expect(seen).to include('de la empresa «Beta»', 'lo último que preguntó fue: «¿cuáles son mis canales?»')
      expect(seen).not_to include('Secreto')
      ask!('otra de beta')
      expect(seen).not_to include('lo último que preguntó')
    end

    it 'de regreso tampoco lee lo de Beta ni lo de antes' do
      choose!(beta)
      ask!('otra de beta')
      choose!(acme)
      ask!('de vuelta')
      expect(seen).to include('lo último que preguntó fue: «otra de beta»')
      expect(seen).not_to match(/Secreto|mis canales/)
      get url
      expect(response.parsed_body['messages'].pluck('company_name')).to eq(%w[Acme Acme Beta Beta Acme Acme])
    end
  end

  it 'los permisos son los de su rol en la empresa elegida' do
    choose!(acme)
    ask!('hola')
    expect(seen).not_to include('NO es Administrador')
    choose!(beta)
    ask!('hola')
    expect(seen).to include('NO es Administrador')
  end

  it 'no cambia a una empresa ajena, suspendida o que no existe' do
    choose!(acme)
    suspended = create(:account, status: :suspended)
    create(:account_user, account: suspended, user: user)
    [dali.id, suspended.id, 0, ''].each do |id|
      post "#{url}/company", params: { account_id: id }
      expect(response).to have_http_status(:forbidden)
    end
    expect(PortalChat.last.support_account_id).to eq(acme.id)
  end

  it 'sin sesión no se puede' do
    cookies.delete('cw_d_session_info')
    choose!(acme)
    expect(response).to have_http_status(:unauthorized)
  end

  it 'si lo sacan de la empresa a media plática, se suelta y no se lee lo de ella' do
    gamma = create(:account, name: 'Gamma')
    create(:account_user, account: gamma, user: user)
    choose!(beta)
    ask!('cosa de beta')
    user.account_users.find_by(account: beta).destroy!

    ask!('hola')
    expect(seen).not_to include('cosa de beta')
    expect(seen).to include('aún no elige empresa')
    expect(PortalChat.last.support_account_id).to be_nil
  end

  it '«Nueva conversación» y otro día empiezan con la última empresa (D3), si sigue siendo suya' do
    choose!(beta)
    ask!('hola')
    post "#{url}/restart"
    expect(PortalChat.order(:id).last).to have_attributes(support_account_id: beta.id)

    travel_to(2.days.from_now) do
      cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
      get url
      expect(response.parsed_body['company']).to include('current' => beta.id)
      user.account_users.find_by(account: beta).destroy!
      get url
      expect(response.parsed_body['company']).to include('current' => acme.id)
    end
  end

  it 'la empresa que sale de la pregunta (una liga) también queda en la pregunta' do
    ask!("/app/accounts/#{beta.id}/conversations/12")
    expect(response.parsed_body['company']).to include('current' => beta.id)
    expect(PortalChatMessage.pluck(:support_account_id)).to eq([beta.id, beta.id])
  end

  it 'en portales de clientes no hay empresa' do
    create(:integrations_hook, account: dali, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    other = create(:portal, slug: 'cliente', account: dali, config: { allowed_locales: %w[es], community: { chat: true } })
    get "/hc/#{other.slug}/chat"
    expect(response.parsed_body['company']).to be_nil
    post "/hc/#{other.slug}/chat/company", params: { account_id: acme.id }
    expect(response).to have_http_status(:unauthorized)
  end

  # E1: quién habla
  it 'cada mensaje dice quién lo escribió; cambiar el nombre no toca las respuestas viejas' do
    ask!('hola')
    get url
    expect(response.parsed_body['agent_name']).to eq('Dali Soporte')
    expect(response.parsed_body['messages'].pluck('author_name')).to eq(['Ana', 'Dali Soporte'])
    expect(response.parsed_body['messages'].first['created_at']).to be_within(60).of(Time.current.to_i)
    expect(seen).to include('Eres Dali Soporte, de Kontrolya')

    portal.update!(config: portal.config.merge('community' => { 'chat' => true, 'agent_name' => 'Sofía' }))
    expect(ask!('otra')).to include('author_name' => 'Sofía')
    expect(seen).to include('Eres Sofía, de Kontrolya')
    expect(PortalChatMessage.answers.order(:id).pluck(:author_name)).to eq(['Dali Soporte', 'Sofía'])
  end
end
