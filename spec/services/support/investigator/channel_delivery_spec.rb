require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I5: se pregunta por WhatsApp o Telegram y la respuesta llega sola por ahí.
# OpenAI y el investigador, simulados.
RSpec.describe Support::Investigator::ChannelDelivery do
  include ActiveJob::TestHelper

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:member) { create(:user, account: kontrolya, role: :administrator, name: 'Equipo') }
  let(:no_cause) { 'raise' }
  let!(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: member.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es],
                              community: { chat: true, case: settings, deep_review: { enabled: true, no_cause: no_cause } } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:ana) { create(:user, account: acme, role: :administrator, name: 'Ana', email: 'ana@acme.test') }
  let(:channel) { create(:channel_telegram, account: kontrolya, bot_token: SecureRandom.hex) }
  let(:inbox) { channel.inbox || create(:inbox, account: kontrolya, channel: channel) }
  let(:source_id) { '5215512345678' }
  let(:contact_inbox) { create(:contact_inbox, contact: create(:contact, account: kontrolya), inbox: inbox, source_id: source_id) }
  let(:conversation) { create(:conversation, account: kontrolya, inbox: inbox, contact: contact_inbox.contact, contact_inbox: contact_inbox) }
  let(:investigation) { SupportInvestigation.last }
  let(:link) { SupportChannelLink.create!(contact_inbox: contact_inbox, user: ana, source_id: source_id, last_used_at: Time.current) }
  let(:replies) { [] }

  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot', message_id: 1 } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    SupportChannelInbox.create!(inbox: inbox, active: true)
    link
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow(Support::Investigator::Database).to receive(:role?).and_return(true)
    report = Support::Report.new(check: 'automation', findings: [Support::Finding.new(code: 'automation.ok', status: 'ok', title: 'Bien')])
    allow(Support::Checks::Automations).to receive(:new) { instance_double(Support::Checks::Automations, call: report) }
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do # rubocop:disable RSpec/AnyInstance
      { 'choices' => [{ 'message' => replies.shift }] } if replies.any?
    end
  end

  def call(name, args = {})
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => name, 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def writes(text)
    message = create(:message, account: kontrolya, inbox: inbox, conversation: conversation, message_type: :incoming, content: text,
                               sender: conversation.contact)
    DaliChannels::ReplyJob.perform_now(message.id)
  end

  def start
    replies.push(call('support_check', checks: ['automation'], problem: 'no etiqueta'), call('investigar_a_fondo'),
                 { 'role' => 'assistant', 'content' => 'No es que esté apagada.' })
    writes('mi automatización no etiqueta')
  end

  def concludes(verdict, confidence: 'alta', **result)
    found = { 'para_el_cliente' => 'Tu regla pide una etiqueta borrada. Elige otra.', 'nota' => 'NOTA' }.merge(result.stringify_keys)
    allow(Support::Investigator::Run).to receive(:new) do |running|
      instance_double(Support::Investigator::Run).tap do |run|
        allow(run).to receive(:call) do
          running.with_lock { running.finish!(verdict: verdict, confidence: confidence, result: running.result.to_h.merge(found)) }
        end
      end
    end
    Support::InvestigateJob.perform_now(investigation)
  end

  def public_messages = conversation.messages.reload.outgoing.where(private: false).order(:id)
  def said = public_messages.pluck(:content)
  def team_notes = conversation.messages.reload.where(private: true).pluck(:content)
  def bells = ana.notifications.where(notification_type: 'support_answer_ready')
  def web_chats = portal.portal_chats.where(user: ana, conversation_id: nil)

  it 'avisa por el canal, y la respuesta llega sola con sus opciones' do
    start
    expect(said.sole).to include('Te contesto por aquí en un par de minutos').and(satisfy { |text| text.exclude?('página') })
    concludes('configuracion')
    expect(said.last).to include('Tu regla pide una etiqueta borrada')
    expect(public_messages.last.content_attributes['items'].pluck('title')).to eq(['Ya quedó', 'Sigue igual'])
    expect([bells.count, web_chats.count, CaseTicket.count]).to eq([0, 0, 0])

    writes('ya quedó')
    expect(said.last).to include('Qué bueno')
    expect(investigation.support_session.reload.status).to eq('resolved')
  end

  it 'sin causa: levanta el caso, sigue una persona por ahí mismo y Dali se calla' do
    start
    concludes('sin_confirmar', confidence: 'baja')
    expect(said.last).to include('no pude confirmar la causa', 'Te contesta por aquí o a tu correo (ana@acme.test)')
    expect(team_notes.sole).to include(CaseTicket.sole.folio, 'Dali no contesta aquí')
    count = said.size
    writes('¿y entonces?')
    expect(said.size).to eq(count)
  end

  context 'when el Centro de ayuda pide preguntar antes' do
    let(:no_cause) { 'ask' }

    it 'pregunta, y con el «sí» lo pasa' do
      start
      concludes('sin_confirmar')
      expect(said.last).to include('¿Se lo paso a una persona')
      expect(CaseTicket.count).to eq(0)
      writes('sí, pásala')
      expect(CaseTicket.sole.case_events.internal_note.map { |event| event.payload['content'] }).to include('NOTA')
      expect(said.last).to include('ya se lo pasé al equipo')
    end
  end

  it 'a los 2 minutos lo pasa a una persona; lo que encuentre después va al caso, no al canal' do
    start
    Support::InvestigationTimeoutJob.perform_now(investigation)
    expect(said.last).to include('tardando más de lo normal')
    count = said.size
    concludes('configuracion')
    expect(said.size).to eq(count)
    expect(CaseTicket.sole.case_events.internal_note.map { |event| event.payload['content'] }).to include('NOTA')
  end

  describe 'si una persona del equipo ya tomó la conversación' do
    before do
      start
      create(:message, account: kontrolya, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'Hola', sender: member)
    end

    it 'Dali no se mete: lo que encontró va como nota, sin caso' do
      Support::InvestigationTimeoutJob.perform_now(investigation)
      expect(investigation.reload.delivered_at).to be_nil
      concludes('sin_confirmar')
      expect(said.last).to eq('Hola')
      expect(team_notes.sole).to include('no etiqueta', 'NOTA')
      expect([CaseTicket.count, bells.count]).to eq([0, 0])
    end
  end

  describe 'si ya no se le puede escribir por ahí' do
    def expect_bell
      expect { concludes('configuracion') }.not_to(change { said.size }) # rubocop:disable RSpec/ExpectChange -- se lee de nuevo cada vez
      chat = web_chats.sole
      expect(chat.messages.sole).to have_attributes(content: include('«no etiqueta»', 'Tu regla pide'), choices: ['Ya quedó', 'Sigue igual'])
      expect(bells.sole).to have_attributes(account: acme, push_message_title: 'Dali terminó de revisar lo que preguntaste',
                                            meta: include('url' => "/hc/#{portal.slug}/es#preguntale-#{chat.id}"))
    end

    it 'se desvinculó' do
      start
      link.revoke!
      expect_bell
    end

    it 'apagaron la bandeja' do
      start
      SupportChannelInbox.find_by(inbox: inbox).update!(active: false)
      expect_bell
    end

    it 'el canal truena: le llega por la campanita, y no se levanta nada dos veces' do
      start
      allow(DaliChannels::Outbox).to receive(:new).and_raise('sin red')
      expect_bell
    end

    it 'el canal truena al pasarlo a una persona: un solo caso, con su nota' do
      start
      allow(DaliChannels::Outbox).to receive(:new).and_raise('sin red')
      concludes('sin_confirmar')
      expect(CaseTicket.sole.case_events.internal_note.map { |event| event.payload['content'] }.count('NOTA')).to eq(1)
      expect(web_chats.sole.messages.sole.case_ticket).to eq(CaseTicket.sole)
    end

    context 'with WhatsApp' do
      let(:channel) do
        create(:channel_whatsapp, account: kontrolya, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
      end

      it 'pasaron las 24 horas' do
        start
        travel_to(25.hours.from_now) { expect_bell }
      end

      it 'dentro de las 24 horas, por WhatsApp' do
        start
        concludes('configuracion')
        expect(said.last).to include('Tu regla pide')
        expect(bells.count).to eq(0)
      end
    end
  end

  it 'si lo quitaron de la empresa mientras tanto, no se le dice nada' do
    start
    ana.account_users.destroy_all
    concludes('configuracion')
    expect([said.size, bells.count, CaseTicket.count]).to eq([1, 0, 0])
  end

  it 'si Dali está contestando otra cosa en esa conversación, espera su turno' do
    start
    key = "dali_channels:turn:#{conversation.id}"
    Redis::LockManager.new.lock(key, 1.minute)
    expect { concludes('configuracion') }.to have_enqueued_job(Support::InvestigateJob).on_queue('medium')
    expect(said.size).to eq(1)
    Redis::LockManager.new.unlock(key)
    2.times { Support::InvestigateJob.perform_now(investigation) }
    expect(said.size).to eq(2)
  end
end
