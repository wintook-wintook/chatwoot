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

    it 'cómo estaba un día; el 2.0 no guarda versiones y lo dice' do
      before_change = 1.minute.from_now.utc
      travel_to(1.hour.from_now) { template.update!(complementary_prompt: 'Otro texto') }
      was = ask('agent_version_at', 'agent' => template.id, 'at' => before_change.strftime('%F %H:%M'))
      expect(was.dig('entrenamiento', 'texto')).to include('@ruta(dudas')
      expect(was['cambio_despues']).to eq(['complementary_prompt'])

      two = create(:tracking_template, account: company, engine: '2', motor2: { 'instructions' => 'Hola' })
      expect(ask('agent_version_at', 'agent' => two.id, 'at' => '2026-12-01')['aviso']).to include('no guarda versiones')
      expect(ask('agent_config', 'agent' => two.id)['ficha']).to include('instructions' => 'Hola')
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
end
