require 'rails_helper'

# G2 (docs/soporte_configuracion_o_codigo_plan.md §3): lo que el investigador lee de un agente IA, y cuándo puede decir «es del código».
RSpec.describe Support::Investigator::AgentTools do
  let(:kontrolya) { create(:account) }
  let(:company) { create(:account) }
  let(:ticket) { CaseTicket.create!(account: kontrolya, title: 'No contesta', contact: create(:contact, account: kontrolya)) }
  let(:toolbox) { Support::Investigator::Toolbox.new(SupportInvestigation.start!(case_ticket: ticket)) }
  let(:inbox) { create(:inbox, account: company) }
  let(:conversation) { create(:conversation, account: company, inbox: inbox) }
  let(:prompt) { "@ruta(dudas #dudas: preguntas generales): -\nEscribe a ana@example.com" }
  let(:template) { create(:tracking_template, account: company, name: 'Vendedor', complementary_prompt: prompt) }
  let!(:incoming) do
    create(:message, account: company, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'Hola', created_at: 1.hour.ago)
  end
  let(:line) { 'app/jobs/contact_tracking_response_analyzer_job.rb' }

  # La nota sale en el idioma del portal (Support::Investigator::Run). Faker en español hace correos con acentos, que no se aceptan.
  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  before do
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
    create(:user, account: company, role: :administrator)
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug)
    Support::Investigator::Database.setup!
    SupportSession.open!(account: company, problem: 'no contesta').update!(case_ticket: ticket)
    create(:contact_tracking, account: company, inbox: inbox, contact: conversation.contact, conversation_id: conversation.id,
                              tracking_template: template, complementary_prompt: prompt, status: 'active', created_at: 2.hours.ago)
  end

  def ask(name, args = {}) = JSON.parse(toolbox.call(name, args))
  def turn(about = nil) = ask('agent_turn', 'conversation' => conversation.display_id, 'about' => about)

  def reply
    create(:message, account: company, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'Claro',
                     created_at: 59.minutes.ago,
                     content_attributes: { 'traza' => { 'ruta' => { 'nombre' => 'dudas' }, 'camino' => 'conversacional' } })
  end

  def error(**attrs)
    SupportInternalError.store!({ account_id: company.id, conversation_id: conversation.id, message_id: incoming.id, source: 'agent_1',
                                  level: 'error', error_class: 'NoMethodError', message: 'x', first_at: 1.hour.ago, app_version: GIT_HASH,
                                  frames: ["#{line}:9 perform"], fingerprint: SecureRandom.hex(16) }.merge(attrs))
    SupportInternalError.order(:id).last
  end

  def proof(table: nil, id: nil, file: nil, line: nil) = { 'hallazgo' => 'x', 'tabla' => table, 'id' => id, 'archivo' => file, 'linea' => line }

  def note(stated, *proofs, agent_case: false)
    Support::Investigator::Note.new({ 'veredicto' => stated, 'seguridad' => 'alta', 'causa' => 'x', 'siguiente' => 'codigo', 'que_hacer' => 'x',
                                      'evidencia' => proofs }, toolbox, agent_case: agent_case)
  end

  describe 'lo que lee' do
    it 'el turno, con la línea de su error; sin correos' do
      error
      read = turn('no contesta')
      expect(read['veredicto']).to include('kind' => 'ours', 'proven' => true)
      expect(read['errores'].first).to include('de_quien' => 'ours', 'lineas' => ["#{line}:9 perform"], 'misma_version_que_hoy' => true)
      expect(toolbox.lines_read).to include([line, 9])
      expect(read['mensaje_del_cliente']).to eq(incoming.id)
    end

    it 'la configuración: la copia que usó esa conversación, tapada, y qué sabe hacer' do
      template.update!(complementary_prompt: "#{prompt}\nNueva línea")
      used = ask('agent_config', 'conversation' => conversation.display_id)
      expect(used['es_copia_vieja']).to be(true)
      expect(used.dig('entrenamiento', 'texto')).to include('2: Escribe a [correo]').and(satisfy { |text| text.exclude?('Nueva línea') })
      expect(used['sabe_hacer']['armar cotizaciones']).to start_with('NO SABE')
      expect(ask('agent_config', 'agent' => template.id).dig('entrenamiento', 'texto')).to include('Nueva línea')
    end

    it 'cómo estaba un día el 1.0' do
      before_change = 1.minute.from_now.utc
      travel_to(1.hour.from_now) { template.update!(complementary_prompt: 'Otro texto') }
      was = ask('agent_version_at', 'agent' => template.id, 'at' => before_change.strftime('%F %H:%M'))
      expect(was.dig('entrenamiento', 'texto')).to include('@ruta(dudas')
      expect(was['cambio_despues']).to eq(['complementary_prompt'])
    end

    it 'el texto de la predefinida que usó en ese mensaje, tapado; las demás no' do
      used = create(:canned_response, account: company, short_code: 'precios', content: 'Cuesta $500. Dudas: ana@example.com')
      create(:canned_response, account: company, short_code: 'otra', content: 'Secreta')
      reply.update!(content_attributes: { 'traza' => { 'ruta' => { 'nombre' => 'dudas' }, 'fuente' => { 'modo' => 'canned_response' },
                                                       'fragmentos' => [{ 'titulo' => 'precios' }] } })
      read = turn('dio mal el precio')
      expect(read['respuestas_predefinidas']).to contain_exactly(include('texto' => 'Cuesta $500. Dudas: [correo]', 'cambio_despues' => true))
      expect(toolbox.rows_read).to include(['canned_responses', used.id])
      expect(ask('read_rows', 'table' => 'canned_responses')['error']).to include('no está permitida')
    end

    it 'nada de otra empresa' do
      other = create(:tracking_template, account: kontrolya)
      error(account_id: kontrolya.id, conversation_id: nil)
      expect(ask('agent_config', 'agent' => other.id)['error']).to include('No encontré')
      expect(ask('agent_version_at', 'agent' => other.id, 'at' => '2026-12-01')['error']).to include('No encontré')
      expect(ask('internal_errors')['errores']).to eq([])
      expect(ask('agent_turn', 'conversation' => 999_999)['error']).to include('No encontré')
    end

    it 'no puede escribir en la base' do
      allow(toolbox.agents).to receive(:errors) { company.update!(name: 'otra') }
      expect(ask('internal_errors')['error']).to include('ReadOnlyError')
      expect(company.reload.name).not_to eq('otra')
    end
  end

  describe '«es del código» solo con prueba' do
    it 'se quedó callado y cita su error guardado' do
      row = error
      turn
      expect(note('codigo', proof(table: 'support_internal_errors', id: row.id)).verdict).to eq('codigo')
      expect(note('codigo', proof(table: 'messages', id: incoming.id)).verdict).to eq('sin_confirmar')
    end

    it 'un error que no es nuestro no es prueba' do
      row = error(error_class: 'OpenAI HTTP 503')
      turn
      expect(note('codigo', proof(table: 'support_internal_errors', id: row.id)).verdict).to eq('sin_confirmar')
    end

    it 'sin error: configuración sana y una línea que sí leyó' do
      reply
      turn
      expect(note('codigo', proof(table: 'messages', id: incoming.id)).verdict).to eq('sin_confirmar')
      ask('read_code', 'path' => line)
      expect(note('codigo', proof(file: line, line: 12)).verdict).to eq('codigo')
      expect(note('codigo', proof(file: line, line: 99_999)).verdict).to eq('sin_confirmar')
    end

    it 'la trampa: parece del código, pero le falta algo a su configuración' do
      reply
      turn('no me agenda citas')
      ask('read_code', 'path' => line)
      refused = note('codigo', proof(file: line, line: 12))
      expect(refused).to have_attributes(verdict: 'sin_confirmar', confidence: 'baja')
      expect(refused.to_s).to include('no hay prueba', 'confirmarlo antes de pasarlo a desarrollo')
    end

    it 'dio mal un dato que salió de su fuente: no es del código aunque cite una línea' do
      reply.update!(content_attributes: { 'traza' => { 'ruta' => { 'nombre' => 'dudas' }, 'fragmentos' => [{ 'titulo' => 'Precios' }] } })
      turn('dio mal el precio')
      ask('read_code', 'path' => line)
      expect(note('codigo', proof(file: line, line: 12)).verdict).to eq('sin_confirmar')
      expect(note('conocimiento', proof(table: 'messages', id: incoming.id)).verdict).to eq('conocimiento')
    end

    it 'si es de un agente y no revisó el mensaje, no' do
      ask('read_code', 'path' => line)
      proofs = [proof(file: line, line: 12), proof(table: 'labels', id: create(:label, account: company).id)]
      ask('read_rows', 'table' => 'labels')
      expect(note('codigo', *proofs).verdict).to eq('codigo') # no es de un agente
      expect(note('codigo', *proofs, agent_case: true).verdict).to eq('sin_confirmar')
      ask('agent_config', 'agent' => template.id)
      expect(note('codigo', *proofs).verdict).to eq('sin_confirmar')
    end
  end

  describe 'repetir la pregunta (G3)' do
    let(:prompt) { "@ruta(dudas #dudas: preguntas generales): -\n@ruta(ventas #ventas: precios): -" }
    let(:classifier) { 'https://api.openai.com/v1/chat/completions' }
    let(:cited) { proof(table: 'messages', id: incoming.id) }

    before do
      create(:integrations_hook, :openai, account: company)
      reply
      turn
    end

    def answers(*routes)
      bodies = routes.map { |name| { status: 200, body: { choices: [{ message: { content: { rama: name }.to_json } }] }.to_json } }
      stub_request(:post, classifier).to_return(*bodies)
    end

    def repeat = ask('agent_repeat', 'conversation' => conversation.display_id)

    it '1.0: cae en otra ruta 1 de 3 → la IA no siguió la indicación, y no es del código' do
      answers('dudas', 'ventas', 'dudas')
      expect(repeat).to include('completas' => true, 'misma_ruta' => 2, 'original' => include('ruta' => 'dudas'))
      expect(note('ia', cited).verdict).to eq('ia')
      expect(note('ia', cited).to_s).to include('3 veces: 2 cayeron en la misma ruta')
      ask('read_code', 'path' => line)
      expect(note('codigo', proof(file: line, line: 12)).verdict).to eq('sin_confirmar')
    end

    it '1.0: las 3 igual → probable al redactar; y una línea leída sí puede ser del código' do
      answers('dudas')
      expect(repeat['misma_ruta']).to eq(3)
      expect(note('ia', cited).verdict).to eq('ia')
      ask('read_code', 'path' => line)
      expect(note('codigo', proof(file: line, line: 12)).verdict).to eq('codigo')
    end

    it 'si OpenAI falla no se lee como otra ruta, ni queda guardado como error de la empresa' do
      stub_request(:post, classifier).to_timeout
      expect { expect(repeat['completas']).to be(false) }.not_to have_enqueued_job(Support::RecordInternalErrorJob)
      expect(note('ia', cited)).to have_attributes(verdict: 'sin_confirmar', to_s: include('alguna no terminó'))
    end

    it 'sin repetir no se acepta; el mismo mensaje no se repite dos veces' do
      expect(note('ia', cited).to_s).to include('no se comprobó')
      answers('dudas')
      repeat
      expect(repeat['error']).to include('ya se repitió')
    end

    it 'sin varias rutas no hay qué comparar: no se gasta' do
      ContactTracking.last.update!(complementary_prompt: '@ruta(dudas #dudas: preguntas generales): -')
      expect(repeat['error']).to include('no tiene varias rutas')
    end

    it 'sin IA de la empresa no se repite' do
      company.hooks.delete_all
      expect(repeat['error']).to include('no está disponible')
    end
  end

  describe 'repetir en el 2.0' do
    let(:template) { create(:tracking_template, account: company, engine: '2', motor2: { 'instructions' => 'Saluda' }) }
    let(:cited) { proof(table: 'messages', id: incoming.id) }

    before do
      create(:integrations_hook, :openai, account: company)
      ContactTracking.last.update!(motor2_state: { 'data' => { 'giro' => 'taller' }, 'case_id' => 9, 'appointment' => { 'id' => 5 } })
      create(:message, account: company, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'Claro',
                       created_at: 59.minutes.ago, content_attributes: { 'motor2' => { 'tools' => [], 'sources' => [], 'events' => [] } })
    end

    def repeat = ask('agent_repeat', 'conversation' => conversation.display_id)

    def note_with(failures)
      Support::Investigator::Note.new({ 'veredicto' => 'ia', 'seguridad' => 'media', 'causa' => 'x', 'siguiente' => 'configuracion',
                                        'que_hacer' => 'x', 'evidencia' => [cited], 'fallas_al_repetir' => failures }, toolbox)
    end

    it 'da las 3 respuestas sin la respuesta original ni las citas o casos reales' do
      seen = []
      allow(Motor2::Probe).to receive(:new).and_wrap_original do |original, *args, **opts|
        seen << opts
        original.call(*args, **opts)
      end
      stub_request(:post, 'https://api.openai.com/v1/chat/completions')
        .to_return(status: 200, body: { model: 'gpt-4.1-mini', usage: { prompt_tokens: 10, completion_tokens: 5 },
                                        choices: [{ message: { content: 'Hola, soy Vendedor' } }] }.to_json)
      expect { repeat.then { |got| expect(got['repeticiones'].pluck('respuesta')).to eq(['Hola, soy Vendedor'] * 3) } }
        .to not_change(Message, :count).and(change { AiUsageDaily.where(account_id: company.id).sum(:calls) }.by(3))
      expect(seen.last[:messages]).to eq([{ role: 'user', content: 'Hola' }])
      expect(seen.last[:state]).to eq('data' => { 'giro' => 'taller' })

      turn
      expect([0, 1, 2, 3, nil].map { |failures| note_with(failures).verdict }).to eq(%w[sin_confirmar ia ia sin_confirmar sin_confirmar])
      expect(note_with(1).to_s).to include('la falla salió en 1')
    end

    it 'si el agente quiso guardar algo, la repetición no vale' do
      allow_any_instance_of(Motor2::Probe).to receive(:call) do # rubocop:disable RSpec/AnyInstance
        company.update!(name: 'otra')
      rescue ActiveRecord::ReadOnlyError => e
        Support::InternalErrors.record(e, source: 'agent_2')
        { reply: 'No pude', trace: {} }
      end
      expect(repeat).to include('completas' => false, 'repeticiones' => all(include('no_vale' => include('quiso guardar'))))
      expect(company.reload.name).not_to eq('otra')
    end
  end

  it 'tampoco culpa al cliente si la falla es nuestra, ni acepta algo sin evidencia' do
    error
    turn
    blamed = note('configuracion', proof(table: 'messages', id: incoming.id))
    expect(blamed.verdict).to eq('sin_confirmar')
    expect(blamed.to_s).to include('falla nuestra comprobada')
    expect(note('limite').verdict).to eq('sin_confirmar')
  end

  it 'avisa si el error es de otra versión del sistema' do
    row = error(app_version: 'vieja')
    turn
    expect(note('codigo', proof(table: 'support_internal_errors', id: row.id)).to_s).to include('versión anterior')
  end

  describe 'la ficha 2.0 de ese día (docs/versiones_ficha_agentes_2_plan.md)' do
    let(:template) do
      travel_to(3.days.ago) { save(nil, 'name' => 'Lía', 'objective' => 'Atender', 'motor2' => { 'instructions' => 'Abrimos de 9 a 18' }) }
    end

    before do
      create(:message, account: company, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'De 9 a 18',
                       created_at: 59.minutes.ago, content_attributes: { 'motor2' => { 'tools' => [], 'sources' => [], 'events' => [] } })
    end

    def save(agent, data) = Motor2::AgentForm.new(company, data, user: nil, template: agent).save
    def edit(at, text) = travel_to(at) { save(template, 'motor2' => { 'instructions' => text }) }
    def at(time) = ask('agent_version_at', 'agent' => template.id, 'at' => time.utc.strftime('%F %H:%M'))

    it 'la de cada fecha, tapada, y en qué versión cambió qué' do
      edit(2.days.ago, 'Abrimos de 9 a 19. Dudas: ana@example.com')
      edit(10.minutes.ago, 'Abrimos de 10 a 20')
      first = at(50.hours.ago)
      field = 'motor2.instructions'
      expect(first).to include('tabla' => 'motor2_versions', 'version' => 1, 'ficha' => include('instructions' => 'Abrimos de 9 a 18'))
      expect(first['cambio_hasta_hoy'])
        .to eq([{ 'campo' => field, 'antes' => 'Abrimos de 9 a 18', 'despues' => 'Abrimos de 10 a 20' }])
      expect(first['guardadas_despues'].map { |each| each.values_at('version', 'cambio') }).to eq([[2, [field]], [3, [field]]])
      expect(at(1.hour.ago)['ficha']['instructions']).to eq('Abrimos de 9 a 19. Dudas: [correo]')
      expect(at(Time.current)).to include('version' => 3, 'cambio_hasta_hoy' => []).and(satisfy { |now| now.exclude?('guardadas_despues') })
      expect(at(5.days.ago)['aviso']).to include('antes no se sabe')
      expect(toolbox.rows_read).to include(['motor2_versions', Motor2Version.last.id])
    end

    it 'dice si hoy hay algo que ninguna versión registró' do
      template.update!(motor2: template.motor2.merge('booking' => { 'appointment_type_id' => 4 }))
      expect(at(Time.current)['aviso']).to include('motor2.booking.appointment_type_id')
    end

    it 'antes de pasarlo a 2.0 contestaba con su Entrenamiento' do
      moved = travel_to(5.days.ago) { create(:tracking_template, account: company, complementary_prompt: prompt) }
      form = Motor2::AgentForm.new(company, { 'motor2' => { 'instructions' => 'x' } }, user: nil, template: moved, source: 'convert')
      travel_to(1.day.ago) { form.save }
      before = ask('agent_version_at', 'agent' => moved.id, 'at' => 2.days.ago.utc.strftime('%F %H:%M'))
      expect(before).to include('motor' => '1', 'entrenamiento' => include('texto' => include('@ruta(dudas')))
      expect(ask('agent_version_at', 'agent' => moved.id, 'at' => Time.current.utc.to_s)).to include('motor' => '2')
    end

    it 'cambió después del mensaje: avisa, y no acepta «código» hasta leer la de ese día' do
      expect(turn).not_to include('ficha_cambio_despues' => be_present)
      edit(10.minutes.ago, 'Abrimos de 10 a 20')
      other = Support::Investigator::Toolbox.new(toolbox.instance_variable_get(:@investigation))
      read = JSON.parse(other.call('agent_turn', 'conversation' => conversation.display_id))
      expect(read['ficha_cambio_despues']).to include('version_de_ese_mensaje' => 1, 'guardadas_despues' => [include('version' => 2)])
      other.call('read_code', 'path' => line)
      kind = lambda do
        Support::Investigator::Verdict.new('codigo', toolbox: other, proofs: [proof(file: line, line: 12)]).kind
      end
      expect(kind.call).to eq('sin_confirmar')
      other.call('agent_version_at', 'agent' => template.id, 'at' => 1.hour.ago.utc.to_s)
      expect(kind.call).to eq('codigo')
    end

    it 'se guardó mientras contestaba: no se sabe cuál usó, y lo dice' do
      edit(1.hour.ago + 20.seconds, 'Abrimos de 10 a 20')
      expect(turn['ficha_cambio_despues']).to include('cambio_mientras_contestaba' => true)
    end
  end
end
