require 'rails_helper'

# docs/dali_soporte_canales_plan.md C4: la pestaña «Dali Soporte» de una bandeja.
RSpec.describe 'Pestaña Dali Soporte de una bandeja', type: :request do
  let(:account) { create(:account) }
  let!(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account, config: { community: { chat: true } }) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana') }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_telegram, account: account)) }
  let(:url) { "/api/v1/accounts/#{account.id}/inboxes/#{inbox.id}/dali_support" }

  def body = response.parsed_body

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
  end

  def ask(verb, path = url, as: admin, **) = send(verb, path, headers: as.create_new_auth_token, as: :json, **)

  it 'la activa y la desactiva, y anota quién' do
    ask(:patch, params: { active: true })
    expect(body).to include('active' => true, 'answering' => true, 'changed_by' => 'Ana', 'channel' => 'Telegram')
    expect(SupportChannelInbox.on?(inbox.id)).to be(true)
    expect(body['link_url']).to end_with("/hc/#{portal.slug}/#{portal.default_locale}#preguntale")
    ask(:patch, params: { active: false })
    expect(SupportChannelInbox.on?(inbox.id)).to be(false)
  end

  it 'con un bot conectado no la activa y dice cuál es' do
    create(:agent_bot_inbox, inbox: inbox, agent_bot: create(:agent_bot, account: account, name: 'Externo'))
    ask(:patch, params: { active: true })
    expect(response).to have_http_status(:unprocessable_entity)
    expect(body['settings']).to include('active' => false, 'blocker' => { 'kind' => 'bot', 'name' => 'Externo' })
  end

  it 'un agente que no es administrador no entra' do
    agent = create(:user, account: account, role: :agent)
    create(:inbox_member, inbox: inbox, user: agent)
    expect([ask(:get, as: agent), ask(:patch, as: agent, params: { active: true })]).to all(eq(401))
  end

  it 'en otra cuenta, o por correo, no aplica' do
    mail = create(:inbox, account: account, channel: create(:channel_email, account: account))
    ask(:get, "/api/v1/accounts/#{account.id}/inboxes/#{mail.id}/dali_support")
    expect(body).to eq({ 'available' => false })
    portal.update!(account: create(:account))
    ask(:get)
    expect(body).to eq({ 'available' => false })
    ask(:patch, params: { active: true })
    expect(response).to have_http_status(:not_found)
  end

  it 'enseña a los vinculados de esa bandeja y puede desvincularlos; los de otra no' do
    link = link_in(inbox, '111')
    whatsapp = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    other = link_in(whatsapp.inbox, '5215512345678')
    ask(:get)
    expect(body).to include('linked' => 1)
    expect(body['links'].first).to include('id' => link.id, 'user' => 'Ana')
    ask(:delete, "#{url}/links/#{other.id}")
    expect(response).to have_http_status(:not_found)
    ask(:delete, "#{url}/links/#{link.id}")
    expect([body['linked'], other.reload.revoked_at]).to eq([0, nil])
  end

  it 'cuenta las preguntas de hoy, y la plática sale con su canal en «Pláticas» y en el historial' do
    conversation = create(:conversation, account: account, inbox: inbox)
    chat = portal.portal_chats.create!(visitor_key: 'u1', conversation: conversation, author_name: 'Ana')
    chat.save_question!('hola', author_name: 'Ana')
    portal.portal_chats.create!(visitor_key: 'u1').save_question!('desde la web', author_name: 'Ana')
    ask(:get)
    expect(body['questions_today']).to eq(1)
    expect(PortalCommunity::ChatArchive.new(portal).row(chat)).to include(channel: 'Telegram', conversation_id: conversation.display_id)
    expect(PortalCommunity::ChatHistory.new(portal: portal, visitor_key: 'u1').list[:chats].pluck(:channel)).to contain_exactly('Telegram', nil)
  end

  def link_in(box, source_id)
    contact_inbox = create(:contact_inbox, contact: create(:contact, account: account), inbox: box, source_id: source_id)
    SupportChannelLink.create!(contact_inbox: contact_inbox, user: admin, source_id: source_id, last_used_at: Time.current)
  end
end
