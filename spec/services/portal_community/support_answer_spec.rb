require 'rails_helper'

# docs/agente_soporte_plan.md F9: «algo no me funciona» en el chat del Centro de ayuda de Dali.
RSpec.describe PortalCommunity::SupportAnswer do
  let(:kontrolya) { create(:account) }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] }) }
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Pedro') }
  let(:chat) { portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{user.id}", user_id: user.id) }
  let(:service) { described_class.new(portal: portal, chat: chat, user: user) }
  let(:replies) { [] }
  let(:sent) { [] }

  def text_reply(content) = { 'role' => 'assistant', 'content' => content }

  def tool_reply(name, args)
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => 'c1', 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  before do
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow(service).to receive(:complete) do |messages|
      sent << messages.deep_dup
      replies.shift
    end
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
  end

  describe '.applies?' do
    it 'solo en el portal de Dali, con sesión, y con un problema o una revisión abierta' do
      expect(described_class.applies?(portal, chat, user, 'no me llegan los correos')).to be(true)
      expect(described_class.applies?(portal, chat, user, '¿cómo creo una campaña?')).to be(false)
      expect(described_class.applies?(portal, chat, nil, 'no me llegan los correos')).to be(false)

      other = create(:portal, slug: 'otro', account: kontrolya, config: { allowed_locales: %w[es] })
      expect(described_class.applies?(other, chat, user, 'no me llegan los correos')).to be(false)

      chat.update!(support_problem: 'no sale')
      expect(described_class.applies?(portal, chat, user, 'Acme')).to be(true)
    end
  end

  it 'con una sola empresa revisa directo, con sus permisos ahí, y la revisión queda en la plática (portal)' do
    replies.push(tool_reply('support_check', { checks: ['system'] }), text_reply('No vemos fallas del sistema.'))

    result = service.answer('no me llegan los mensajes')
    expect(result).to have_attributes(content: 'No vemos fallas del sistema.', failed: nil)
    session = chat.reload.support_session
    expect(session).to have_attributes(account_id: acme.id, user_id: user.id, source: 'portal', problem: 'no me llegan los mensajes')
    expect(chat.support_account_id).to eq(acme.id)
    expect(sent.first.first[:content]).to include('«Acme»')
  end

  it 'con varias empresas pregunta con botones, guarda el problema y lo revisa al elegir' do
    beta = create(:account, name: 'Beta')
    create(:account_user, account: beta, user: user)

    ask = I18n.with_locale(:es) { service.answer('no sale mi campaña') }
    expect(ask).to have_attributes(choices: %w[Acme Beta], content: include('¿De cuál'))
    expect(chat.reload.support_problem).to eq('no sale mi campaña')
    expect(sent).to be_empty

    replies.push(text_reply('Revisé Beta.'))
    expect(described_class.new(portal: portal, chat: chat, user: user).tap { |s| allow(s).to receive(:complete).and_return(replies.shift) }
                          .answer('Beta').content).to eq('Revisé Beta.')
    expect(chat.reload).to have_attributes(support_account_id: beta.id, support_problem: nil)
  end

  it 'la siguiente pregunta sigue la misma revisión (session_id) y una función que no es de soporte se niega' do
    replies.push(tool_reply('support_check', { checks: ['system'] }), text_reply('Listo.'))
    service.answer('no me llegan los mensajes')
    first = chat.reload.support_session_id

    replies.push(tool_reply('support_check', { checks: ['screen'] }), tool_reply('propose_note', { text: 'x' }), text_reply('Ok'))
    service.answer('sigue sin llegar')
    expect(chat.reload.support_session_id).to eq(first)
    expect(SupportSession.find(first).checks.pluck('check')).to eq(%w[system screen])
    expect(sent.last.last[:content]).to include('función desconocida')
  end

  it 'sin respuesta de la IA lo dice, sin tronar' do
    replies.push(nil)
    expect(service.answer('no me llegan los mensajes')).to have_attributes(failed: true, content: be_present)
  end

  it 'con un modelo que razona: revisa por /responses y contesta igual' do
    allow(described_class).to receive(:chosen_model).and_return('gpt-6.2-sol')
    allow(service).to receive(:complete).and_call_original
    said = { status: 'completed', model: 'gpt-6.2-sol', usage: {}, output: [{ type: 'message', content: [{ text: 'Revisé.' }] }] }
    asked = stub_request(:post, Kontrolya::OpenaiRequest::RESPONSES)
            .with(body: hash_including('model' => 'gpt-6.2-sol', 'store' => false)).to_return(status: 200, body: said.to_json)
    expect(service.answer('no salen mis mensajes').content).to eq('Revisé.')
    expect(asked).to have_been_requested
  end
end
