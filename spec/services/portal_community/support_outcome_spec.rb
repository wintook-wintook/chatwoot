require 'rails_helper'

# docs/soporte_eficiente_plan.md F3: «Ya quedó» / «Sigue igual» después de un diagnóstico, en el chat de Dali.
RSpec.describe PortalCommunity::SupportOutcome do
  around { |example| I18n.with_locale(:es) { example.run } }

  let(:kontrolya) { create(:account) }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es], default_locale: 'es' })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :administrator, email: 'outcome@example.com') }
  let(:session) { SupportSession.open!(account: acme, user: user, source: 'portal', problem: 'no me llegan los correos') }
  let(:chat) do
    portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{user.id}", user_id: user.id, support_account: acme, support_session: session)
  end
  let(:replies) { [] }
  let(:sent) { [] }

  def found(*codes, action: 'Reconecta el correo.')
    findings = codes.map { |code| Support::Finding.new(code: code, status: 'fail', title: "Falla #{code}", action: action) }
    session.record!(Support::Report.new(check: 'channel', findings: findings))
  end

  def dali
    PortalCommunity::DaliAnswer.new(portal: portal, chat: chat, user: user).tap do |service|
      allow(service).to receive(:post_raw) do |_key, body|
        sent << body.deep_dup
        { 'choices' => [{ 'message' => replies.shift }] }
      end
    end
  end

  # Lo mismo que ChatsController#dali_reply.
  def say(text)
    history = chat.reload.current_history
    chat.save_question!(text, author_name: 'Pedro')
    result = dali.answer(text, history: history)
    chat.save_answer!(content: result.content, answered: result.answered, support: result.support, choices: result.choices.to_a)
  end

  def diagnosed = chat.save_answer!(content: 'Se desconectó.', answered: true, support: true, choices: ['Ya quedó', 'Sigue igual'])

  def text_reply(content) = { 'role' => 'assistant', 'content' => content }

  def check_reply(*checks)
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => 'c1', 'type' => 'function',
                         'function' => { 'name' => 'support_check', 'arguments' => { checks: checks }.to_json } }] }
  end

  before do
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
  end

  it 'los botones salen con un diagnóstico; no con un vistazo ni si ya terminó' do
    outcome = described_class.new(chat: chat, user: user, handoff: nil)
    found('channel.email.overview')
    expect(outcome.choices(session)).to eq([])
    found('channel.email.imap_auth')
    expect(outcome.choices(session)).to eq(['Ya quedó', 'Sigue igual'])
    session.resolve!
    expect(outcome.choices(session)).to eq([])
    expect(outcome.choices(nil)).to eq([])
  end

  it '«Ya quedó»: la resuelve y aprende la solución, sin llamar al modelo; vale aunque ya estuviera sin confirmar' do
    found('channel.email.imap_auth')
    diagnosed
    session.update!(status: 'unconfirmed')
    expect(say('ya quedó, gracias').content).to include('Lo marco como resuelto')
    expect(sent).to be_empty
    expect(session.reload.status).to eq('resolved')
    expect(session.solution).to have_attributes(source: 'catalog', codes: ['channel.email.imap_auth'], worked_count: 1)
  end

  it 'con varias causas no adivina cuál fue, salvo la que arregló con el botón' do
    found('channel.email.imap_auth', 'channel.email.no_members')
    expect(session.solved_code).to be_nil
    log = SupportFixLog.create!(account: acme, user: user, support_session: session, fix_key: 'x', finding_code: 'channel.email.no_members')
    expect(session.solved_code).to eq('channel.email.no_members')
    log.update!(undone_at: Time.current)
    diagnosed
    say('Ya quedó')
    expect(session.reload).to have_attributes(status: 'resolved', solution: nil)
  end

  it '«Sigue igual»: la primera vez vuelve a revisar sabiendo qué ya dijo; la segunda ofrece a una persona' do
    found('channel.email.imap_auth')
    diagnosed
    replies.push(check_reply('screen'), text_reply('Falta la contraseña de aplicación.'))
    second = say('Sigue igual')
    expect(sent.first[:messages].first[:content]).to include('SIGUE IGUAL', 'Falla channel.email.imap_auth', "session_id #{session.id}")
    expect(sent.second[:messages].last[:content]).to include('still_note')
    expect(second.choices).to include('Ya quedó', 'Sigue igual')
    expect(session.reload).to have_attributes(status: 'open', still_failing_count: 1)

    allow(portal).to receive(:chat_case_enabled?).and_return(true)
    third = say('no, sigue igual')
    expect(third).to have_attributes(content: include('lo mejor es que lo vea una persona', '¿Le paso'), choices: ['Sí, pásala', 'No, sigo aquí'])
    expect(sent.size).to eq(2)
  end

  it 'solo justo después de los botones, y solo de su revisión en la empresa de la que hablan' do
    found('channel.email.imap_auth')
    diagnosed
    outcome = described_class.new(chat: chat, user: user, handoff: nil)
    history = chat.messages.to_a
    expect(outcome.reply(history, 'ya quedó pero ahora no salen las campañas')).to be_nil
    chat.update!(support_account: create(:account))
    expect(outcome.reply(history, 'Ya quedó')).to be_nil
    chat.update!(support_account: acme)
    session.update!(user: create(:user, account: acme, email: 'otra@example.com'))
    expect(outcome.reply(history.each(&:reload), 'Ya quedó')).to be_nil
    expect(session.reload.status).to eq('open')
  end
end
