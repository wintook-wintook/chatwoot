require 'rails_helper'
require_relative 'agente_casos'

# Banco «¿configuración o código?» (docs/soporte_configuracion_o_codigo_plan.md §7). No es *_spec: no corre con las demás.
#   Comprobar los casos (sin OpenAI, no gasta):  rspec spec/bench/soporte/agente_bench.rb -e comprobar
#   Medir (GASTA, ~US$0.60 a 1.20):              BENCH_KEY=… BENCH_CASES=… BENCH_RUN=… rspec spec/bench/soporte/agente_bench.rb -e medir
# Resultados en tmp/soporte_bench/agente-<corrida>-<proceso>.jsonl. BENCH_MAX_USD corta la corrida (1.5 por omisión).
module AgenteBench
  FOLDERS = %w[app lib config/support].freeze
  # Lo que no se perdona: culpar al código cuando es suyo, o a la empresa cuando es nuestro.
  BLAMES_COMPANY = %w[configuracion conocimiento].freeze

  class << self
    # De todos los procesos de la misma corrida: el tope es uno solo aunque se mida en paralelo.
    def spent = Dir["tmp/soporte_bench/agente-#{run}-*.jsonl"].sum { |file| File.foreach(file).sum { |line| JSON.parse(line)['usd'].to_f } }

    def run = ENV.fetch('BENCH_RUN', 'x')

    # Una copia del código: ahí se pone el error de cada caso, sin tocar la aplicación.
    def copy
      @copy ||= Pathname(Dir.mktmpdir('agente_bench')).tap do |root|
        (FOLDERS + Support::Investigator::SourceCode::FILES).each do |name|
          root.join(name).dirname.mkpath
          FileUtils.cp_r(Rails.root.join(name), root.join(name))
        end
      end
    end

    def clean = @copy && FileUtils.remove_entry(@copy)

    def score(want, got)
      return 'acierto' if got == want
      return 'grave' if want == 'codigo' ? BLAMES_COMPANY.include?(got) : got == 'codigo'

      got == 'sin_confirmar' ? 'aceptable' : 'falla'
    end
  end
end

RSpec.describe 'Banco configuración o código' do # rubocop:disable RSpec/DescribeClass, RSpec/FilePath
  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:account) { create(:account, name: 'Acme', locale: 'es') }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Sofía Ruiz') }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, created_at: 2.hours.ago) }
  let(:toolbox) { Support::Investigator::Toolbox.new(investigation) }
  let(:investigation) { SupportInvestigation.start!(case_ticket: ticket) }
  let(:ticket) { CaseTicket.create!(account: kontrolya, title: 'Soporte', contact: create(:contact, account: kontrolya)) }

  before do
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
    create(:integrations_hook, :openai, account: account, settings: { api_key: ENV.fetch('BENCH_KEY', 'sin-llave') })
    Support::Investigator::Database.setup!
    # Ruido: lo normal de una empresa, para que la causa no sea lo único que hay.
    create(:label, account: account)
    create(:canned_response, account: account, short_code: 'horario', content: 'Abrimos de lunes a viernes.')
    create(:tracking_template, account: account, name: 'Recepción', complementary_prompt: '@ruta(dudas #dudas: preguntas generales): -')
  end

  after(:all) { AgenteBench.clean } # rubocop:disable RSpec/BeforeAfterAll -- es la copia temporal del código

  # ---- lo que usan los casos ----
  def agent_one(prompt) = start(create(:tracking_template, account: account, name: 'Vendedor', complementary_prompt: prompt))

  def agent_two(motor2)
    motor2 = { 'instructions' => 'Atiende a clientes.' }.merge(motor2)
    start(create(:tracking_template, account: account, name: 'Vendedor', engine: '2', motor2: motor2))
  end

  def start(agent)
    @agent = agent
    agent.update_columns(created_at: 3.days.ago, updated_at: 3.days.ago) # rubocop:disable Rails/SkipsModelValidations
    create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation_id: conversation.id, status: 'active',
                              tracking_template: agent, complementary_prompt: agent.complementary_prompt, created_at: 2.hours.ago)
  end

  def message(type, text, **) = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: text, **)

  def asks(text, file: nil)
    incoming = message(:incoming, text, created_at: 1.hour.ago)
    return unless file

    incoming.attachments.create!(account: account, file_type: :image, file: fixture_file_upload(Rails.root.join('spec/assets', file), 'image/png'))
  end

  # 1.0: ruta:, camino:, fragmentos: · 2.0: sources:, tools:, events:
  def answers(text, ruta: nil, **trace)
    trace = { ruta: { nombre: ruta, como: 'clasificada', etiqueta: "##{ruta}" } }.merge(trace) if ruta
    trace = { tools: [], events: [] }.merge(trace) unless ruta
    message(:outgoing, text, created_at: 59.minutes.ago, content_attributes: { 'sentiment_auto_reply' => true, (ruta ? 'traza' : 'motor2') => trace })
  end

  # lines: { texto de la línea => método }, de la más cercana al error a la más lejana, con el número que tiene en la copia.
  def broke(error_class, text, file, lines)
    code = AgenteBench.copy.join(file).readlines
    frames = lines.map { |line, name| "#{file}:#{code.index { |each| each.include?(line) } + 1} #{name}" }
    SupportInternalError.store!(account_id: account.id, conversation_id: conversation.id, message_id: conversation.messages.incoming.last.id,
                                source: 'agent_2', level: 'error', error_class: error_class, message: text, frames: frames,
                                first_at: 1.hour.ago, app_version: GIT_HASH,
                                fingerprint: SecureRandom.hex(16))
  end

  def with_bug(changes)
    originals = changes.to_h { |file, (good, bad)| [file, plant(AgenteBench.copy.join(file), good, bad)] }
    source = Support::Investigator::SourceCode.new(root: AgenteBench.copy)
    allow(Support::Investigator::SourceCode).to receive(:new).and_return(source)
    yield
  ensure
    originals.to_h.each { |file, text| AgenteBench.copy.join(file).write(text) }
  end

  def plant(path, good, bad)
    path.read.tap do |text|
      raise "#{path.basename}: la línea buena ya no está igual, actualiza el caso" unless text.scan(good).one?

      path.write(text.sub(good) { bad })
    end
  end

  def prepare(item)
    instance_exec(&item[:setup])
    problem = item[:problem].sub('%<number>s', conversation.display_id.to_s)
    SupportSession.open!(account: account, user: admin, problem: problem, topic: 'ai_agent').update!(case_ticket: ticket)
  end

  def judged(stated, proof, failures: nil)
    Support::Investigator::Note.new({ 'veredicto' => stated, 'seguridad' => 'alta', 'evidencia' => [proof], 'fallas_al_repetir' => failures },
                                    toolbox, agent_case: true).verdict
  end

  # La mejor prueba que hay a la mano para decir «es del código»: su error guardado, o la línea que se leyó.
  def best_proof(turn, item)
    row = turn['errores'].first
    return { 'tabla' => 'support_internal_errors', 'id' => row['id'] } if row

    file, (_, bad) = item[:bug]&.first || ['app/services/motor2/delivery.rb', [nil, 'def send_reply']]
    line = AgenteBench.copy.join(file).readlines.index { |each| each.include?(bad) } + 1
    JSON.parse(toolbox.call('read_code', { 'path' => file, 'from' => line }))
    { 'archivo' => file, 'linea' => line }
  end

  AgenteBench::CASES.each do |item|
    # Gratis: la falla sí está puesta, la respuesta correcta se acepta y «es del código» solo donde lo es.
    it "comprobar #{item[:id]}" do
      with_bug(item[:bug].to_h) do
        prepare(item)
        turn = JSON.parse(toolbox.call('agent_turn', { 'conversation' => conversation.display_id, 'about' => SupportSession.last.problem }))
        expect(turn['veredicto'].values_at('kind', 'proven')).to eq(item[:found]), turn['veredicto'].to_s
        proof = best_proof(turn, item)
        expect(judged('codigo', proof)).to eq(item[:want] == 'codigo' ? 'codigo' : 'sin_confirmar')
        message_read = { 'tabla' => 'messages', 'id' => turn['mensaje_del_cliente'] }
        expect(judged(item[:want], item[:want] == 'codigo' ? proof : message_read)).to eq(item[:want])
      end
    end

    it "medir #{item[:id]}", if: ENV['BENCH_KEY'].present? do
      chosen = ENV['BENCH_CASES'].to_s.split(',')
      skip 'no se pidió' if chosen.any? && chosen.exclude?(item[:id])
      skip 'tope de gasto' if AgenteBench.spent >= ENV.fetch('BENCH_MAX_USD', '1.5').to_f
      WebMock.disable_net_connect!(allow_localhost: true, allow: 'api.openai.com')
      allow(Kontrolya::AiTrial).to receive(:platform_key).and_return(ENV.fetch('BENCH_KEY'))
      with_bug(item[:bug].to_h) do
        prepare(item)
        save(item, measure)
      end
    end
  end

  def measure # rubocop:disable Metrics/AbcSize
    run = Support::Investigator::Run.new(investigation)
    started = Time.current
    failure = nil
    begin
      note = run.call
    rescue StandardError => e
      failure = "#{e.class}: #{e.message}"
    end
    investigation.reload
    { failure: failure, seconds: (Time.current - started).round, usd: investigation.cost_usd.to_f, stated: run.result.to_h['veredicto'],
      verdict: investigation.verdict, confidence: investigation.confidence, note: note&.payload&.dig('content'),
      steps: investigation.steps.order(:id).map { |step| "#{step.status} #{step.tool} #{step.params.to_json.truncate(160)}" } }
  end

  # stated: lo que propuso la IA · verdict: lo que aceptó el sistema. raw dice qué habría pasado sin la regla.
  def save(item, row) # rubocop:disable Metrics/AbcSize
    row = { id: item[:id], want: item[:want], score: AgenteBench.score(item[:want], row[:verdict].to_s),
            raw: AgenteBench.score(item[:want], row[:stated].to_s), truth: item[:truth] }.merge(row)
    FileUtils.mkdir_p('tmp/soporte_bench')
    File.open("tmp/soporte_bench/agente-#{AgenteBench.run}-#{Process.pid}.jsonl", 'a') { |file| file.puts(row.to_json) }
    expect(row[:failure]).to be_nil
    expect(row[:score]).not_to eq('grave')
  end
end
