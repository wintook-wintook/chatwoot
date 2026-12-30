require 'rails_helper'

# docs/dali_soporte_canales_plan.md C0: contestar sin navegador (lo demás se prueba en chats_controller_spec y chat_cases_spec).
RSpec.describe PortalCommunity::ChatReply do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:config) { { allowed_locales: %w[es], default_locale: 'es', community: { chat: true, limits: { questions_per_visitor: 2 } } } }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account, config: config) }
  let(:chat) { portal.portal_chats.create!(visitor_key: 'x1') }
  let(:dali) do
    instance_double(PortalCommunity::DaliAnswer, answer: PortalCommunity::DaliAnswer::Result.new(
      content: 'Tu bandeja está desconectada', choices: ['Sigue igual'], article_ids: [], answered: true, support: true
    ))
  end
  let(:guides) do
    instance_double(PortalCommunity::ChatAnswer, answer: PortalCommunity::ChatAnswer::Result.new(content: 'No lo encontré', article_ids: [],
                                                                                                 answered: false, failed: false))
  end

  before do
    allow(PortalCommunity::DaliAnswer).to receive(:new).and_return(dali)
    allow(PortalCommunity::ChatAnswer).to receive(:new).and_return(guides)
    allow(PortalCommunity::DaliGap).to receive(:unanswered)
  end

  def answer(who) = described_class.new(portal: portal, chat: chat, user: who, author_name: 'Luis').answer('no me llegan')

  it 'con usuario contesta Dali y guarda la pregunta, la respuesta y sus botones' do
    expect(answer(user)).to have_attributes(content: 'Tu bandeja está desconectada', choices: ['Sigue igual'], support: true)
    expect(chat.messages.pick(:role, :author_name)).to eq(%w[user Luis])
    expect(PortalCommunity::ChatAnswer).not_to have_received(:new)
  end

  it 'sin usuario solo las guías, aunque sea el portal de Dali; si no supo, anota el hueco' do
    reply = answer(nil)
    expect(reply).to have_attributes(content: 'No lo encontré', support: false)
    expect(PortalCommunity::DaliAnswer).not_to have_received(:new)
    expect(PortalCommunity::DaliGap).to have_received(:unanswered).with(portal, reply)
  end

  it 'el tope por persona no cuenta las de otra' do
    limiter = PortalCommunity::Limiter
    key = SecureRandom.hex(4)
    expect(Array.new(3) { limiter.chat_exceeded?(portal, key) }).to eq([false, false, true])
    expect(limiter.chat_exceeded?(portal, "#{key}b")).to be(false)
  end

  it 'si escribió una contraseña, el sistema le dice que la cambie' do
    reply = I18n.with_locale(:es) do
      described_class.new(portal: portal, chat: chat, user: user).answer('mi contraseña es Perrito2026')
    end
    expect(reply.content).to start_with('Escribiste una contraseña en este chat: cámbiala')
    expect(reply.content).not_to include('Perrito2026')
  end
end
