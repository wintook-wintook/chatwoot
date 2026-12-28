require 'rails_helper'

# docs/dali_soporte_canales_plan.md C1: la persona saca su código y ve y quita sus canales, con la sesión del panel.
RSpec.describe 'Centro de ayuda · canales vinculados', type: :request do
  let(:dali) { create(:account) }
  let(:slug) { Assistant::GuidePublisher.portal_slug }
  let(:portal) { create(:portal, slug: slug, account: dali, config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true } }) }
  let(:user) { create(:user, account: create(:account)) }
  let(:url) { "/hc/#{portal.slug}/chat/channels" }
  let(:switch) { 'true' }
  let(:inbox) { create(:inbox, account: dali, channel: create(:channel_telegram, account: dali)) }

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
  end

  around { |example| with_modified_env('DALI_SOPORTE_CANALES' => switch) { example.run } }

  def link_for(owner)
    contact_inbox = create(:contact_inbox, contact: create(:contact, account: dali, name: 'Ana'), inbox: inbox, source_id: owner.id.to_s)
    SupportChannelLink.create!(contact_inbox: contact_inbox, user: owner, source_id: contact_inbox.source_id, last_used_at: Time.current)
  end

  it 'da un código que vincula a quien tiene la sesión' do
    post "#{url}/code"
    expect(response.parsed_body).to match('code' => /\ADALI \w{4}-\w{4}\z/, 'minutes' => 10)
    expect(response.headers['Cache-Control']).to include('no-store')
    expect(PortalCommunity::ChannelLinker.spend(PortalCommunity::ChannelLinker.code_in(response.parsed_body['code']))).to eq(user.id.to_s)
  end

  it 'enseña solo los suyos y los desvincula; el de otra persona no existe' do
    mine = link_for(user)
    other = link_for(create(:user, account: dali))
    get url
    expect(response.parsed_body['links'].map { |row| row.slice('id', 'channel', 'who') })
      .to eq([{ 'id' => mine.id, 'channel' => 'Telegram', 'who' => 'Ana' }])

    delete "#{url}/#{other.id}"
    expect(response).to have_http_status(:not_found)
    delete "#{url}/#{mine.id}"
    expect([mine.reload.revoked_at, other.reload.revoked_at]).to match([be_present, nil])
  end

  it 'sin sesión no da nada' do
    cookies.delete('cw_d_session_info')
    post "#{url}/code"
    expect(response).to have_http_status(:unauthorized)
  end

  it 'en el portal de un cliente no existe' do
    client = create(:portal, slug: 'cliente', account: dali, config: { allowed_locales: %w[es], community: { chat: false } })
    client.update_columns(config: client.config.deep_merge('community' => { 'chat' => true })) # rubocop:disable Rails/SkipsModelValidations
    post "/hc/#{client.slug}/chat/channels/code"
    expect(response).to have_http_status(:unauthorized)
  end

  context 'with el interruptor apagado' do
    let(:switch) { 'false' }

    it 'no ofrece ni da códigos, pero deja quitar los que ya había' do
      link = link_for(user)
      get url
      expect(response.parsed_body['enabled']).to be(false)
      post "#{url}/code"
      expect(response).to have_http_status(:not_found)
      delete "#{url}/#{link.id}"
      expect(link.reload.revoked_at).to be_present
    end
  end
end
