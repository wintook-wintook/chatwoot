require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I4: de la pregunta en el chat a la respuesta que llega sola. OpenAI y el investigador, simulados.
RSpec.describe PortalCommunity::DeepReview do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:owner) { create(:user, account: kontrolya, role: :administrator) }
  let(:deep) { { enabled: true, no_cause: 'raise' } }
  let(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: owner.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { chat: true, case: settings, deep_review: deep } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :administrator, email: 'pedro@acme.test') }
  let(:chat) { portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{user.id}", user_id: user.id, support_account_id: acme.id) }
  let(:replies) { [] }
  let(:sent) { [] }
  let(:investigation) { SupportInvestigation.last }
  let(:found) { [Support::Finding.new(code: 'automation.ok', status: 'ok', title: 'Todo en orden')] }

  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  before do
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow(Support::Investigator::Database).to receive(:role?).and_return(true)
    allow(Support::Checks::Automations).to receive(:new) do
      instance_double(Support::Checks::Automations, call: Support::Report.new(check: 'automation', findings: found))
    end
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
      sent << body.deep_dup
      { 'choices' => [{ 'message' => replies.shift }] } if replies.any?
    end
  end

  def call(name, args = {})
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => name, 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def say(text) = { 'role' => 'assistant', 'content' => text }

  # Cada pregunta es otra petición: la plática se lee de nuevo.
  def ask(text, channel: nil)
    PortalCommunity::ChatReply.new(portal: portal, chat: PortalChat.find(chat.id), user: user, channel: channel).answer(text)
  end

  def offered = sent.first[:tools].map { |tool| tool[:function][:name] }

  def start
    replies.push(call('support_check', checks: ['automation'], problem: 'no etiqueta'), call('investigar_a_fondo'), say('No es que esté apagada.'))
    ask('mi automatización no etiqueta')
  end

  # El investigador concluye esto cuando le toca correr.
  def concludes(verdict, confidence: 'alta')
    allow(Support::Investigator::Run).to receive(:new) do |running|
      instance_double(Support::Investigator::Run).tap do |run|
        allow(run).to receive(:call) do
          running.with_lock do
            kept = running.result.to_h.merge('para_el_cliente' => 'Tu regla pide una etiqueta borrada. Elige otra.', 'nota' => 'NOTA')
            running.finish!(verdict: verdict, confidence: confidence, result: kept)
          end
        end
      end
    end
    Support::InvestigateJob.perform_now(investigation)
  end

  def shown = PortalCommunity::ChatMessagesJson.new(portal, company_ids: [acme.id]).rows(chat.messages.reload.to_a)

  it 'avisa e investiga en segundo plano, con tope de 2 minutos' do
    message = nil
    at_limit = a_value_within(5.seconds).of(2.minutes.from_now)
    expect { message = start }.to have_enqueued_job(Support::InvestigateJob).on_queue('medium')
                              .and have_enqueued_job(Support::InvestigationTimeoutJob).at(at_limit)
    expect(message.content).to start_with('No es que esté apagada.').and end_with('puedes cerrar la página y volver.')
    expect(message.choices).to be_empty
    expect(shown.last[:investigating]).to be(true)
  end

  it 'la respuesta llega sola, con sus botones, sin caso y sin otra llamada al modelo del chat' do
    start
    concludes('configuracion')
    expect(shown.last).to include(content: include('Tu regla pide una etiqueta borrada'), choices: ['Ya quedó', 'Sigue igual'], investigating: false)
    expect(shown.pluck(:investigating)).to all(be(false))
    expect(CaseTicket.count).to eq(0)
    expect(sent.size).to eq(3)

    expect(ask('Ya quedó').content).to include('Qué bueno')
    expect(investigation.support_session.reload.status).to eq('resolved')
  end

  it 'si después de investigar «Sigue igual», ofrece una persona sin gastar otra vuelta, y el caso lleva la nota' do
    start
    concludes('configuracion')
    before = sent.size
    offer = ask('Sigue igual')
    expect(offer.choices).to eq(['Sí, pásala', 'No, sigo aquí'])
    expect(sent.size).to eq(before)
    ticket = ask('Sí, pásala').case_ticket
    expect(ticket.case_events.internal_note.map { |event| event.payload['content'] }).to include('NOTA')
  end

  describe 'sin causa confirmada' do
    it '«raise»: levanta el caso solo y lo dice' do
      start
      concludes('sin_confirmar', confidence: 'baja')
      expect(shown.last).to include(content: include('no pude confirmar la causa. Se lo pasé', 'pedro@acme.test'), has_case: true, choices: [])
      expect(CaseTicket.count).to eq(1)
    end

    context 'when el Centro de ayuda pide preguntar antes' do
      let(:deep) { { enabled: true, no_cause: 'ask' } }

      it 'no levanta nada hasta el «sí», y entonces lleva la nota' do
        start
        concludes('sin_confirmar', confidence: 'baja')
        expect(shown.last).to include(content: end_with('con todo lo que ya revisé?'), choices: ['Sí, pásala', 'No, sigo aquí'], has_case: false)
        expect(CaseTicket.count).to eq(0)
        ticket = ask('Sí, pásala').case_ticket
        expect(ticket.case_events.internal_note.map { |event| event.payload['content'] }.count('NOTA')).to eq(1)
      end

      it 'si dice que no, no hay caso' do
        start
        concludes('sin_confirmar')
        ask('No, sigo aquí')
        expect(CaseTicket.count).to eq(0)
      end
    end
  end

  it 'a los 2 minutos pasa a una persona; lo que encuentre después va al caso, no al chat' do
    start
    2.times { Support::InvestigationTimeoutJob.perform_now(investigation) }
    expect(shown.last).to include(content: include('tardando más de lo normal'), has_case: true)
    count = chat.messages.count
    concludes('configuracion')
    expect(chat.messages.count).to eq(count)
    expect(CaseTicket.last.case_events.internal_note.map { |event| event.payload['content'] }.count('NOTA')).to eq(1)
    expect(CaseTicket.count).to eq(1)
  end

  it 'si ya contestó, el tope de 2 minutos no dice nada más' do
    start
    concludes('configuracion')
    expect { Support::InvestigationTimeoutJob.perform_now(investigation) }.not_to change(PortalChatMessage, :count)
  end

  it 'si la investigación truena, también contesta: pasa a una persona' do
    start
    allow(Support::Investigator::Run).to receive(:new).and_raise(Support::Investigator::Model::Unavailable)
    Support::InvestigateJob.perform_now(investigation)
    expect(shown.last).to include(content: include('Se lo pasé'), has_case: true)
  end

  it 'si mientras preguntó otra cosa, dice de cuál le contesta' do
    start
    replies.push(say('Se hace en Ajustes.'))
    ask('¿cómo agrego una etiqueta?')
    concludes('configuracion')
    expect(shown.last[:content]).to start_with('Sobre lo que preguntaste antes («no etiqueta»):')
  end

  describe 'no se investiga' do
    # Lo que se le contesta al modelo.
    def refusal
      start
      sent.last[:messages].last[:content]
    end

    after { expect(SupportInvestigation.where(delivered_at: nil).count).to eq(0) } # rubocop:disable RSpec/ExpectInHook

    context 'when la revisión ya trajo la causa' do
      let(:found) { [Support::Finding.new(code: 'automation.off', status: 'fail', title: 'Está apagada', action: 'Préndela')] }

      it('explica la causa') { expect(refusal).to include('ya trajo la causa') }
    end

    it 'si ya llegó a su tope de hoy: no truena ni lo promete' do
      stub_const('SupportInvestigation::CHAT_PER_PERSON', 0)
      expect(refusal).to include('no se puede revisar a fondo')
      expect(chat.messages.last.content).to eq('No es que esté apagada.')
    end

    it 'dos veces del mismo problema' do
      start
      concludes('esperado')
      replies.push(call('investigar_a_fondo'), say('No encontré más.'))
      ask('¿y si lo revisas otra vez?')
      expect(SupportInvestigation.count).to eq(1)
    end

    it 'por WhatsApp todavía no' do
      replies.push(say('Hola'))
      ask('hola', channel: 'WhatsApp')
      expect(offered).not_to include('investigar_a_fondo')
    end

    context 'when está apagado, como sale de fábrica' do
      let(:deep) { nil }

      it 'el modelo ni la ve' do
        replies.push(say('Hola'))
        ask('hola')
        expect(offered).to include('support_check')
        expect(offered).not_to include('investigar_a_fondo')
        expect(sent.first[:messages].first[:content]).not_to include('investigar_a_fondo')
      end

      it 'y si la pide de todos modos, no corre' do
        expect(refusal).to include('desconocida')
        expect(SupportInvestigation.count).to eq(0)
      end
    end
  end

  it 'solo el portal de Dali la prende, y lo que no es válido vuelve a lo de siempre' do
    other = create(:portal, account: kontrolya, slug: 'otro', config: { community: { deep_review: { enabled: true, no_cause: 'borrar' } } })
    expect(other.reload.deep_review).to eq('enabled' => false, 'no_cause' => 'raise')
    expect(portal.deep_review).to eq('enabled' => true, 'no_cause' => 'raise')
  end
end
