require 'rails_helper'

# G1 (docs/soporte_configuracion_o_codigo_plan.md §3): por qué un agente no hizo lo que debía, sin IA.
RSpec.describe Support::Checks::AgentTurn do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:prompt) { "@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(citas #citas: quiere una cita): - -> @agendar_calendar" }
  let(:template) { create(:tracking_template, account: account, name: 'Vendedor', complementary_prompt: prompt) }
  let(:check) do
    described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin)))
  end
  let!(:incoming) { message(:incoming, '¿Cuánto cuesta?', created_at: 1.hour.ago) }

  before do
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
    create(:canned_response, account: account)
    create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation_id: conversation.id,
                              tracking_template: template, complementary_prompt: prompt, status: 'active', created_at: 2.hours.ago)
  end

  def message(type, content, **attrs)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: content, **attrs)
  end

  def reply(trace, engine: 'traza', **attrs)
    message(:outgoing, 'Respuesta', created_at: 59.minutes.ago, content_attributes: { engine => trace, 'sentiment_auto_reply' => true }, **attrs)
  end

  def run(about = nil, **) = check.call(conversation_id: conversation.display_id, about: about, **)
  def finding(report, code) = report.findings.find { |item| item.code == code }

  def internal_error(**attrs)
    SupportInternalError.store!({ account_id: account.id, conversation_id: conversation.id, message_id: incoming.id, source: 'agent_1',
                                  level: 'error', error_class: 'NoMethodError', message: 'undefined method', first_at: 1.hour.ago,
                                  frames: ['app/jobs/contact_tracking_response_analyzer_job.rb:9 perform'],
                                  fingerprint: SecureRandom.hex(16) }.merge(attrs))
  end

  describe 'paso 1: ¿le tocaba contestar?' do
    it 'si algo lo calla, esa es la causa y no se busca más' do
      allow(TrackingCampaign).to receive(:silences_conversation?).and_return(true)
      internal_error
      report = run
      expect(check.verdict).to eq(kind: 'expected', code: 'ai_agent.conversation.campaign_paused', proven: true)
      expect(report.findings.map(&:code)).not_to include('agent_turn.ours.internal_error')
    end

    it 'si contestó, lo que hoy lo calla no explica esa respuesta' do
      reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase' })
      ContactTracking.where(conversation_id: conversation.id).update_all(status: 'cancelled') # rubocop:disable Rails/SkipsModelValidations
      run
      expect(check.verdict[:kind]).to eq('none')
    end
  end

  describe 'paso 2: ¿tronó algo?' do
    it 'callado y con una falla en una línea nuestra: es nuestra, sin enseñarle la línea' do
      internal_error
      found = finding(run, 'agent_turn.ours.internal_error')
      expect(check.verdict).to eq(kind: 'ours', code: 'agent_turn.ours.internal_error', proven: true)
      expect(found.to_h.to_s).not_to match(/\.rb|NoMethodError/)
      expect(found.signature).to eq('NoMethodError|app/jobs/contact_tracking_response_analyzer_job.rb|perform')
    end

    it 'con dos errores nuestros distintos no se sabe cuál fue: sin firma' do
      internal_error
      internal_error(frames: ['app/models/label.rb:3 title'])
      expect(finding(run, 'agent_turn.ours.internal_error').signature).to be_nil
    end

    it 'si contestó, o hubo plan B, es sospecha' do
      internal_error(level: 'warning')
      run
      expect(check.verdict).to include(kind: 'ours', proven: false)
    end

    it 'la llave, Google y los servicios externos no son falla nuestra' do
      { 'OpenAI HTTP 401' => 'setup', 'OpenAI HTTP 503' => 'provider', 'Net::ReadTimeout' => 'provider',
        'Google::Apis::AuthorizationError' => 'setup', 'NoMethodError' => 'ours' }.each do |error_class, kind|
        SupportInternalError.delete_all
        internal_error(error_class: error_class, message: nil)
        run
        expect(check.verdict).to include(kind: kind, proven: true), error_class
      end
    end

    it 'el de otro mensaje no cuenta, y sin línea nuestra no se dice que es nuestra' do
      internal_error(message_id: incoming.id + 999)
      run
      expect(check.verdict[:kind]).to eq('none')
      internal_error(frames: [])
      run
      expect(check.verdict).to include(kind: 'none', proven: false)
    end
  end

  describe 'paso 3: ¿se lee lo que está escrito?' do
    it '«ya corregí el prompt y sigue igual»: usa la copia anterior' do
      reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase' })
      template.update!(complementary_prompt: "#{prompt}\nSé breve.")
      run('Ya corregí el prompt y sigue igual')
      expect(check.verdict).to eq(kind: 'setup', code: 'agent_turn.setup.stale_copy', proven: true)
      run('contestó raro')
      expect(check.verdict).to include(code: 'agent_turn.setup.stale_copy', proven: false)
    end

    context 'when a route names a source that does not exist' do
      let(:prompt) { '@ruta(precios #precios: cuánto cuesta): @buscar_foro(Foro que no existe)' }

      it 'es la causa si es la ruta de ese mensaje; si no, sospecha' do
        reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'conversacional' })
        run
        expect(check.verdict).to eq(kind: 'setup', code: 'agent_turn.setup.source_not_found', proven: true)
      end
    end
  end

  describe 'paso 4: ¿sabe hacerlo?' do
    before { reply({ 'ruta' => { 'nombre' => 'citas' }, 'camino' => 'conversacional' }) }

    it '«no me agenda citas»: sin calendario, y con calendario ya no' do
      run('no me agenda citas')
      expect(check.verdict).to eq(kind: 'setup', code: 'agent_turn.setup.no_calendar', proven: true)

      calendar = UserCalendarIntegration.create!(account: account, user: admin, google_email: 'yo@x.com', tokens: {})
      template.update!(calendar_integration_ids: [calendar.id])
      run('no me agenda citas')
      expect(check.verdict[:kind]).to eq('none')
    end

    it '«no manda el catálogo»: el agente no tiene archivos' do
      run('no manda el catálogo')
      expect(check.verdict).to include(code: 'agent_turn.setup.no_files', proven: true)
    end

    it '«no manda la cotización»: el 1.0 no sabe' do
      run('no manda la cotización')
      expect(check.verdict).to eq(kind: 'limit', code: 'agent_turn.limit.quote', proven: true)
    end
  end

  describe 'paso 5: ¿qué hizo?' do
    it 'buscó y no encontró: falta en su fuente' do
      reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase', 'seleccion' => { 'ninguna' => true, 'falta' => 'el precio del plan' } })
      found = finding(run, 'agent_turn.knowledge.not_found')
      expect(found).to have_attributes(status: 'fail', detail: include('el precio del plan'))
      expect(check.verdict[:kind]).to eq('knowledge')
    end

    it '«dio mal el precio»: de qué respuesta salió, como sospecha' do
      reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase', 'fragmentos' => [{ 'titulo' => 'Precios 2025' }] })
      found = finding(run('dio mal el precio'), 'agent_turn.knowledge.check_source')
      expect(found).to have_attributes(status: 'warn', title: include('«Precios 2025»'))
      expect(check.verdict).to include(kind: 'knowledge', proven: false)
    end

    it 'si todo está bien, dice que no lo encontró' do
      reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase' })
      expect(finding(run, 'agent_turn.none.unproven')).to have_attributes(status: 'unknown', action: include('caso'))
    end
  end

  describe 'el mensaje señalado' do
    it 'la respuesta que salió mal, no la última' do
      bad = reply({ 'ruta' => { 'nombre' => 'precios' }, 'camino' => 'kbase', 'seleccion' => { 'ninguna' => true } })
      message(:incoming, 'Gracias', created_at: 30.minutes.ago)
      message(:outgoing, 'De nada', created_at: 29.minutes.ago, content_attributes: { 'traza' => { 'camino' => 'conversacional' } })
      run
      expect(check.verdict[:kind]).to eq('none')
      run(nil, message_id: bad.id)
      expect(check.turn.incoming).to eq(incoming)
      expect(check.verdict[:kind]).to eq('knowledge')
    end

    it 'una respuesta de horas después no es de ese mensaje' do
      message(:incoming, '¿Hola?', created_at: 10.minutes.ago)
      message(:outgoing, 'Hola', created_at: 9.minutes.ago, content_attributes: { 'traza' => { 'camino' => 'conversacional' } })
      run(nil, message_id: incoming.id)
      expect(check.turn.reply).to be_nil
    end
  end

  describe 'motor 2.0' do
    let(:template) { create(:tracking_template, account: account, name: 'Vendedor', engine: '2', motor2: motor2) }
    let(:motor2) { { 'sources' => [], 'skills' => {} } }

    it 'habilidad apagada, y prendida sin calendario' do
      reply({ 'sources' => [], 'tools' => [], 'events' => [] }, engine: 'motor2')
      run('no me agenda citas')
      expect(check.verdict).to include(code: 'agent_turn.setup.off_appointments', proven: true)
      template.update!(motor2: { 'skills' => { 'appointments' => { 'on' => true } } })
      run('no me agenda citas')
      expect(check.verdict).to include(code: 'agent_turn.setup.no_calendar', proven: true)
    end

    it 'la fuente que ya no existe es la causa si no encontró nada' do
      template.update!(motor2: { 'sources' => ['google_sheet:999999'] })
      reply({ 'sources' => [{ 'name' => 'Precios', 'found' => [] }] }, engine: 'motor2')
      run
      expect(check.verdict).to include(code: 'agent_turn.setup.source_gone', proven: true)
    end

    it 'buscó y no encontró' do
      reply({ 'sources' => [{ 'name' => 'Precios', 'found' => [] }] }, engine: 'motor2')
      run
      expect(check.verdict).to include(code: 'agent_turn.knowledge.not_found', proven: true)
    end
  end

  it 'nunca le habla al cliente de «configuración» o «código», ni comparte sus nombres en lo que se aprende' do
    sources = Rails.root.glob('app/services/support/turn_review/*.rb').map(&:read).join.lines.grep_v(/^\s*#/).join
    expect(sources).not_to match(/configuraci[oó]n|\bcódigo\b/i)
    expect(sources.scan(/action: '[^']*'/)).to all(satisfy { |text| text.exclude?('#{') })
    expect(sources).not_to match(/action: "/)
  end

  it 'un paso que truena no tumba la revisión' do
    allow(Support::TurnReview::SetupOne).to receive(:new).and_return(instance_double(Support::TurnReview::SetupOne).tap do |step|
      allow(step).to receive(:call).and_raise('x')
    end)
    expect(run.findings.map(&:code)).to include('agent_turn.none.step_unavailable')
  end
end
