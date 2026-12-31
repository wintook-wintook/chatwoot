require 'rails_helper'

# docs/dali_soporte_canales_plan.md C1: la persona saca su código y ve y quita sus canales, con la sesión del panel.
RSpec.describe 'Centro de ayuda · canales vinculados', type: :request do
  let(:dali) { create(:account) }
  let(:slug) { Assistant::GuidePublisher.portal_slug }
  let(:portal) { create(:portal, slug: slug, account: dali, config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true } }) }
  let(:user) { create(:user, account: create(:account)) }
  let(:url) { "/hc/#{portal.slug}/chat/channels" }
  let(:active) { true }
  let(:inbox) { create(:inbox, account: dali, channel: create(:channel_telegram, account: dali)) }

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
    portal
    SupportChannelInbox.create!(inbox: inbox, active: active)
  end

  def link_for(owner)
    contact_inbox = create(:contact_inbox, contact: create(:contact, account: dali, name: 'Ana'), inbox: inbox, source_id: owner.id.to_s)
    SupportChannelLink.create!(contact_inbox: contact_inbox, user: owner, source_id: contact_inbox.source_id, last_used_at: Time.current)
  end

  it 'da un código que vincula a quien tiene la sesión' do
    inbox.channel.update!(bot_name: 'bot')
    post "#{url}/code"
    expect(response.parsed_body).to match('code' => /\ADALI \w{4}-\w{4}\z/, 'minutes' => 10,
                                          'targets' => [{ 'channel' => 'Telegram', 'name' => '@bot', 'url' => 'https://t.me/bot' }])
    expect(response.headers['Cache-Control']).to include('no-store')
    expect(PortalCommunity::ChannelLinker.spend(PortalCommunity::ChannelLinker.code_in(response.parsed_body['code']))).to eq(user.id.to_s)
  end

  it 'no manda a una bandeja que ya atiende otro agente' do
    allow(DaliChannels).to receive(:blocker).and_return({ kind: 'agent', name: 'Vendedor' })
    post "#{url}/code"
    expect(response.parsed_body['targets']).to eq([])
  end

  it 'de WhatsApp da el número con su liga; de un canal sin liga, el nombre de la bandeja' do
    whatsapp = create(:channel_whatsapp, account: dali, phone_number: '+5215512345678', sync_templates: false, validate_provider_config: false)
    expect(SupportChannelInbox.new(inbox: whatsapp.inbox).target)
      .to eq(channel: 'WhatsApp', name: '+5215512345678', url: 'https://wa.me/5215512345678')
    inbox.channel.bot_name = nil
    expect(SupportChannelInbox.new(inbox: inbox).target).to eq(channel: 'Telegram', name: inbox.name, url: nil)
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

  context 'with ninguna bandeja activa' do
    let(:active) { false }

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
