require 'rails_helper'

# docs/mejoras_agente_soporte_plan.md F2: hablar con una persona → caso interno con la plática.
RSpec.describe PortalCommunity::HumanHandoff do
  around { |example| I18n.with_locale(:es) { example.run } }

  let(:account) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:requester) { create(:user, account: account, name: 'Ana', email: 'handoff-ana@example.com') } # en español Faker da correos con acentos
  let(:team) { create(:team, account: account, name: 'soporte') }
  let(:user) { create(:user, account: create(:account), name: 'Pedro', email: 'pedro@example.com') }
  let(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(account).first.id, mode: 'internal',
                 requester_id: requester.id, team_id: team.id, priority: 'medium' }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true, case: settings } })
  end
  let(:chat) { portal.portal_chats.create!(account: account, visitor_key: "u#{user.id}", user_id: user.id) }
  let(:handoff) { described_class.new(portal: portal, chat: chat, user: user) }

  before do
    chat.messages.create!(role: 'user', content: 'me marca error los mensajes de whatsapp')
    chat.messages.create!(role: 'assistant', content: handoff.offer[:ask], choices: handoff.offer[:choices], answered: true, support: true)
  end

  def reply(text) = handoff.reply(chat.messages.order(:id).to_a, text)

  it 'con «sí» levanta el caso con la plática, para el equipo del portal; una plática, un caso' do
    result = reply('Sí, pásala')
    expect(result[:content]).to include('pedro@example.com')
    expect(result[:ticket]).to have_attributes(team_id: team.id, origin: 'internal', title: include('me marca error'))
    expect(result[:ticket].description).to include('Pedro', 'me marca error los mensajes de whatsapp')

    chat.messages.last.update!(case_ticket: result[:ticket])
    expect { expect(reply('si')[:ticket]).to eq(result[:ticket]) }.not_to change(CaseTicket, :count)
  end

  it 'solo un sí claro cuenta; con «no» no levanta nada y lo demás sigue con el modelo' do
    expect(reply('no gracias')).to eq(content: I18n.t('portal_community.chat.handoff.declined'))
    ['si no me llegan mensajes', '¿cuánto tardan?', 'sirve'].each { |text| expect(reply(text)).to be_nil }
    chat.messages.create!(role: 'assistant', content: 'Otra cosa', answered: true)
    expect(reply('sí')).to be_nil
    expect(CaseTicket.where(account: account)).to be_empty
  end

  it 'con el tope diario de casos no abre otro' do
    allow(PortalCommunity::ChatCase).to receive(:over_limit?).and_return(true)
    expect(reply('si')).to eq(content: I18n.t('portal_community.chat.handoff.limit'))
  end
end
