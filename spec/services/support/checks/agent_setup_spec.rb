require 'rails_helper'

# docs/dali_primera_respuesta_plan.md P1, P2 y P6: la causa sin que la persona diga en qué conversación, y lo que ya se corrigió.
RSpec.describe Support::Checks::AgentSetup do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:grant) { Access::Grant.for(account.account_users.find_by(user: admin)) }

  before do
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
  end

  def attend(agent, talk = conversation)
    create(:contact_tracking, account: account, inbox: inbox, contact: talk.contact, conversation_id: talk.id, status: 'active',
                              tracking_template: agent, complementary_prompt: agent.complementary_prompt, created_at: 2.hours.ago)
    agent
  end

  def one(prompt, name: 'Vendedor') = create(:tracking_template, account: account, name: name, complementary_prompt: prompt)
  def two(motor2, name: 'Vendedor') = create(:tracking_template, account: account, name: name, engine: '2', motor2: motor2)
  def check(about, **) = Support::Checks::AiAgent.new(account: account, user: admin, grant: grant).call(about: about, **)
  def found(report) = report.findings.reject { |item| item.status == 'ok' }.to_h { |item| [item.code.delete_prefix('agent_turn.'), item.status] }

  def talk(asked, answered, **attrs)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: asked, created_at: 1.hour.ago)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, content: answered,
                     created_at: 59.minutes.ago, content_attributes: { 'sentiment_auto_reply' => true }.merge(attrs))
  end

  it 'la acción que no se ejecuta es causa si se queja de ella; si no, solo sospecha' do
    attend one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(fallas #fallas: reporta una falla): " \
               '@buscar_predefinidas @crear_ticket')
    report = check('cuando un cliente reporta una falla mi agente no levanta el caso')
    expect(found(report)).to include('setup.action_trapped_in_source' => 'fail')
    expect(report.findings.map(&:title)).to include('«Vendedor»: Hay algo mal escrito en el Entrenamiento del agente')
    expect(found(check('mi agente no saluda'))).to include('setup.action_trapped_in_source' => 'warn', 'none.need_conversation' => 'unknown')
  end

  it 'las conversaciones en curso siguen con la copia anterior' do
    agent = attend one("@ruta(horario #horario: a qué hora abren): -\nHorario: de 9 a 18.")
    expect(found(check('ya le cambié el horario a mi agente y sigue contestando el de antes'))).not_to include('setup.stale_copy')
    agent.update!(complementary_prompt: agent.complementary_prompt.sub('9 a 18', '10 a 20'))
    expect(found(check('ya le cambié el horario a mi agente y sigue contestando el de antes'))).to include('setup.stale_copy' => 'fail')
    expect(found(check('mi agente no saluda'))).to include('setup.stale_copy' => 'warn')
  end

  it 'la fuente borrada del 2.0, si se queja de lo que sabe' do
    attend two({ 'sources' => ['google_sheet:999999'] })
    expect(found(check('mi agente antes daba los precios y ahora dice que no los sabe'))).to eq('setup.source_gone' => 'fail')
  end

  # A1 (docs/dali_terceros_y_correo_plan.md §7)
  it 'lo que no pudo contestar en la semana, por tema, separando «no estaba» de «la fuente falló»' do
    attend one("@ruta(precios #precios: cuánto cuesta): {{hoja:Precios}}\n@ruta(otros #otros: lo demás): @buscar_predefinidas")
    source = create(:knowledge_source, account: account, name: 'Precios', source_type: 'google_sheet')
    lacked = lambda { |route, what, **more|
      { 'traza' => { 'ruta' => { 'nombre' => route }, 'seleccion' => { 'ninguna' => true, 'falta' => what } }.merge(more) }
    }
    talk('¿tienen estacionamiento?', 'No tengo ese dato', **lacked.call('otros', 'si hay estacionamiento'))
    talk('¿y estacionamiento?', 'No sé', **lacked.call('otros', 'si hay estacionamiento'))
    source.update_columns(sync_status: 'error', last_synced_at: nil, updated_at: 2.hours.ago) # rubocop:disable Rails/SkipsModelValidations
    talk('¿cuánto cuesta?', 'No sé', **lacked.call('precios', 'el precio'))

    report = check('¿qué le falta a mi agente?')
    by = report.findings.index_by { |item| item.code.delete_prefix('agent_turn.') }
    expect(by['knowledge.unanswered']).to have_attributes(title: include('1 pregunta sin contestar'), detail: include('«otros»: 1 (faltó si hay'))
    expect(by['provider.unanswered_failed'].detail).to include('«precios»: 1')
    expect(found(check('mi agente no saluda'))).not_to include('knowledge.unanswered')
  end

  it 'con varios agentes no se sabe de cuál habla: sospecha, salvo que lo nombre' do
    attend two({ 'sources' => ['google_sheet:999999'] })
    attend two({ 'instructions' => 'Cobra.' }, name: 'Cobranza'), create(:conversation, account: account, inbox: inbox)
    expect(found(check('mi agente no sabe los precios'))).to include('setup.source_gone' => 'warn', 'none.need_conversation' => 'unknown')
    expect(found(check('mi agente Vendedor no sabe los precios'))).to eq('setup.source_gone' => 'fail')
  end

  it 'si todo está bien armado pide la conversación; sin queja, no; sin entrar a Agentes IA no enseña nada del agente' do
    attend one('@ruta(horario #horario: a qué hora abren): -')
    expect(found(check('mi agente contestó mal'))).to eq('none.need_conversation' => 'unknown')
    expect(found(check('¿qué agente atiende Ventas?'))).to eq({})
    allow(grant).to receive(:allowed?).with('ai_agents').and_return(false)
    expect(found(check('mi agente contestó mal'))).to eq('none.need_conversation' => 'unknown')
  end

  describe 'en una conversación' do
    def turn(about)
      Support::Checks::AgentTurn.new(account: account, user: admin, grant: grant).call(conversation_id: conversation.display_id, about: about)
    end

    it 'le llegó {{archivo}} con el archivo subido y bien escrito: es nuestro; si no lo tiene, no' do
      agent = attend one("@ruta(precios #precios: cuánto cuesta): -\nSi piden la lista, manda {{lista_precios}}.")
      talk('¿Me mandas la lista?', 'Aquí la tienes:')
      about = 'a mi cliente le llegó {{lista_precios}} escrito en vez del archivo'
      expect(found(turn(about))).not_to include('ours.file_not_sent')
      file = create(:ai_agent_attachment, account: account, tracking_template: agent, name: 'lista_precios', created_at: 1.day.ago)
      expect(found(turn(about))).to include('ours.file_not_sent' => 'fail')
      file.update!(created_at: 1.minute.ago)
      expect(found(turn(about))).not_to include('ours.file_not_sent')
    end

    it 'la ficha 2.0 cambió después de esa respuesta: qué decía y qué dice; sin cambios, nada' do
      save = lambda do |agent, text|
        data = { 'name' => 'Vendedor', 'objective' => 'Atender', 'motor2' => { 'instructions' => text } }
        Motor2::AgentForm.new(account, data, user: admin, template: agent).save
      end
      agent = attend(travel_to(3.days.ago) { save.call(nil, 'Contesta dudas. Horario: de 9 a 18.') })
      talk('¿A qué hora cierran?', 'A las 6.', 'motor2' => { tools: [], events: [], sources: [] })
      expect(found(turn('dijo mal la hora'))).to include('none.unproven')
      travel_to(10.minutes.ago) { save.call(agent.reload, 'Contesta dudas. Horario: de 10 a 20.') }

      item = turn('dijo mal la hora').findings.find { |each| each.code == 'agent_turn.none.changed_since' }
      expect(item).to have_attributes(status: 'warn', detail: include('decían: «Horario: de 9 a 18.»', 'Ahora dicen: «Horario: de 10 a 20.»'))
      allow(grant).to receive(:allowed?).and_call_original
      allow(grant).to receive(:allowed?).with('ai_agents').and_return(false)
      expect(turn('dijo mal la hora').findings.filter_map(&:detail).join).not_to include('9 a 18')
    end
  end
end
