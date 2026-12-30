require 'rails_helper'

# A2 (docs/dali_terceros_y_correo_plan.md §7): Dali usa lo que ya sabe el Probador. Sin IA.
RSpec.describe Support::TurnReview::TesterMark do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:tester) { create(:user, account: account, role: :agent) }
  let(:sandbox) { AgentTester::Sandbox.new(account) }
  let(:agent) do
    create(:tracking_template, account: account, name: 'Becas', testing: true,
                               complementary_prompt: '@ruta(becas #becas: descuentos): @buscar_predefinidas')
  end
  let(:conversation) { sandbox.start(agent, user: tester) }
  let(:checks) { {} }
  let!(:reply) { say('¿hay descuento?', 'Hay 52% de descuento') }

  before do
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
    create(:canned_response, account: account)
  end

  def say(asked, answered, trace = { 'ruta' => { 'nombre' => 'becas' }, 'camino' => 'kbase' })
    sandbox.say(conversation, asked)
    conversation.messages.create!(account: account, inbox: conversation.inbox, message_type: :outgoing, content: answered,
                                  content_attributes: { 'sentiment_auto_reply' => true, 'traza' => trace })
  end

  def mark(kind = 'prompt', message: reply, **attrs)
    AgentTestLog.create!({ account: account, tracking_template: agent, user: tester, engine: '1', kind: kind, conversation_id: conversation.id,
                           message_id: message.id, feedback: 'La primera beca: 38%', note: 'inventó el 52%', reply: message.content,
                           diagnosis: { 'text' => 'Es del prompt: agrega esto en «Becas» de su Entrenamiento.',
                                        'suggestion' => 'Ofrece solo la primera beca' } }
                         .merge(attrs))
  end

  def check(user = admin)
    checks[user] ||= Support::Checks::AgentTurn.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user)))
  end

  def report(user = admin, **) = check(user).call(conversation_id: conversation.display_id, **)

  def codes(found) = found.findings.map(&:code).grep(/tester/).map { |code| code.split('.').last }
  def finding(found, code) = found.findings.find { |item| item.code.end_with?(code) }

  it 'compara lo que contestó con lo que se esperaba y dice lo más probable, sin darlo por comprobado' do
    mark
    found = report(message_id: reply.id)
    expect(finding(found, 'tester_expected').detail).to include('52% de descuento', 'La primera beca: 38%', 'inventó el 52%')
    expect(finding(found, 'tester_prompt').to_h.to_s).to include('le falta una indicación', 'Ofrece solo la primera beca', 'no está comprobado')
    expect(check.verdict).to eq(kind: 'setup', code: 'agent_turn.setup.tester_prompt', proven: false)
  end

  it 'si se comprobó otra causa, manda esa y no lo que cree el entrenador' do
    unknown = say('¿y transporte?', 'No sé', { 'seleccion' => { 'ninguna' => true, 'falta' => 'rutas de transporte' } })
    mark('model', message: unknown)
    found = report(message_id: unknown.id)
    expect(check.verdict).to include(code: 'agent_turn.knowledge.not_found', proven: true)
    expect(codes(found)).to eq(%w[tester_expected])
  end

  it 'sin señalar un mensaje, habla del último 👎 sin corregir' do
    mark
    say('gracias', 'De nada')
    expect(codes(report)).to include('tester_expected', 'tester_prompt')
  end

  it 'ya corregida, descartada o sin calificar: no inventa una causa' do
    log = mark(status: 'passed', retest: { 'at' => Time.current })
    expect(codes(report(message_id: reply.id))).to eq(%w[tester_expected tester_passed])
    log.update!(status: 'dismissed', dismissed_reason: 'Así debe contestar')
    expect(finding(report(message_id: reply.id), 'tester_dismissed').detail).to eq('Así debe contestar')
    expect(check.verdict[:code]).to be_nil
    log.destroy!
    expect(codes(report(message_id: reply.id))).to eq(%w[tester_unrated])
  end

  it 'quien solo prueba ve la suya, sin la causa; las de otros, no' do
    mark
    expect(codes(report(tester))).to eq(%w[tester_expected tester_review])
    expect { report(create(:user, account: account, role: :agent)) }.to raise_error(ArgumentError, /No encontré/)
  end

  it 'cada tipo de diagnóstico tiene su texto, también los que se agreguen' do
    expect(described_class::LIKELY.keys).to match_array(AgentTester::Trainer::KINDS)
    expect(AgentTestLog::KINDS - described_class::LIKELY.keys).to eq(%w[pending question])
  end

  describe '¿qué le falta a mi agente?' do
    def summary = Support::TurnReview::TesterSummary.new(agent).call

    def tested(id, *results)
      batch = AgentTestCase.find(id).batch
      results.each_with_index do |ok, index|
        AgentTestRun.create!(account: account, batch: batch, tracking_template: agent, status: 'done', created_at: (results.size - index).hours.ago,
                             results: [{ case_id: id, ok: ok }])
      end
    end

    it 'junta los 👎 por causa y las pruebas que se rompieron' do
      expect(summary).to eq([])
      mark
      mark(message: say('¿y otra?', 'No'))
      mark('content', message: say('¿costo?', '$1'))
      mark('content', status: 'passed')
      batch = AgentTestBatch.create!(account: account, name: 'Lote', tracking_template: agent)
      broken = batch.cases.create!(account: account, name: 'Saluda', messages: ['hola'])
      fine = batch.cases.create!(account: account, name: 'Costo', messages: ['¿costo?'])
      tested(broken.id, true, false)
      tested(fine.id, false, true)

      marks, tests = summary
      expect(marks.title).to start_with('3 respuestas marcadas')
      expect(marks.detail).to match(/Le falta una indicación: 2.*Su fuente no tiene bien ese dato: 1/)
      expect(tests.title).to eq('1 de sus 2 pruebas falla')
      expect(tests.detail).to eq('Antes salían bien: «Saluda».')
    end
  end
end
