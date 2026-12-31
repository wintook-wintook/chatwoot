require 'rails_helper'
require_relative ['platica_casos', ENV['BENCH_SET'].presence].compact.join('_') # BENCH_SET: 2 a 7

# Banco «Dali investiga en la plática» · I6: el recorrido completo del chat (Dali, investigación y la respuesta que llega). No es *_spec.
#   Ensayar (IA simulada, no gasta):  rspec spec/bench/soporte/platica_bench.rb
#   Medir (GASTA, ~US$1 a 1.50):      BENCH_KEY=… BENCH_RUN=… BENCH_CASES=… rspec spec/bench/soporte/platica_bench.rb
# BENCH_TALK_ONLY=1: solo lo que contesta Dali, sin la investigación (barato).
# Resultados en tmp/soporte_bench/platica-<corrida>.jsonl. BENCH_MAX_USD (2 por omisión) es de toda la corrida: antes de cada llamada se
# compara lo gastado, más lo que podría costar esa llamada. Uno a la vez: comparten el candado de los topes y el portal.
module PlaticaBench
  CALL_MAX = 0.12

  class << self
    def run = ENV.fetch('BENCH_RUN', 'ensayo')
    def file(kind) = "tmp/soporte_bench/platica-#{run}#{kind}"
    def spent = File.exist?(file('.usd')) ? File.foreach(file('.usd')).sum(&:to_f) : 0.0
    def spend(usd) = File.open(file('.usd'), 'a') { |out| out.puts(usd) }
    def room? = spent + CALL_MAX <= ENV.fetch('BENCH_MAX_USD', '2').to_f

    def copy
      @copy ||= Pathname(Dir.mktmpdir('platica_bench')).tap do |root|
        (Support::Investigator::SourceCode::FOLDERS + Support::Investigator::SourceCode::FILES).each do |name|
          root.join(name).dirname.mkpath
          FileUtils.cp_r(Rails.root.join(name), root.join(name))
        end
      end
    end

    def clean = @copy && FileUtils.remove_entry(@copy)
  end

  # USD por millón: entrada, ya vista, salida. El modelo de Dali: SUPPORT_CHAT_MODEL=gpt-6-luna.
  DALI_PRICES = { 'gpt-4o' => [2.5, 1.25, 10.0], 'gpt-6-luna' => [0.10, 0.01, 0.50], 'gpt-6.1-terra' => [1.0, 0.05, 5.0],
                  'gpt-6.2-sol' => [2.0, 0.10, 10.0] }.freeze

  module DaliMeter
    def post_raw(key, body)
      return unless PlaticaBench.room?

      super.tap do |reply|
        usage = reply.to_h['usage'] or next
        cached = usage.dig('prompt_tokens_details', 'cached_tokens').to_i
        input, seen, output = DALI_PRICES.fetch(reply['model'].sub(/-\d{4}-\d{2}-\d{2}\z/, ''))
        PlaticaBench.spend((((usage['prompt_tokens'] - cached) * input) + (cached * seen) + (usage['completion_tokens'] * output)) / 1e6)
      end
    end
  end

  module ModelMeter
    def call(**)
      raise Support::Investigator::Model::Unavailable, 'tope del banco' unless PlaticaBench.room?

      super.tap { |reply| PlaticaBench.spend(reply.cost) }
    end
  end
end

RSpec.describe 'Banco plática' do # rubocop:disable RSpec/DescribeClass, RSpec/FilePath
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers
  include PlaticaBench::Extra if defined?(PlaticaBench::Extra) # las ayudas de la ronda 5

  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  let(:real) { ENV['BENCH_KEY'].present? }
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:owner) { create(:user, account: kontrolya, role: :administrator, name: 'Soporte') }
  let(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: owner.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { allowed_locales: %w[es], default_locale: 'es',
                              community: { chat: true, case: settings, deep_review: { enabled: true, no_cause: 'raise' } } })
  end
  let(:account) { create(:account, name: 'Acme', locale: 'es') }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Sofía Ruiz') }
  let(:inbox) do
    create(:inbox, account: account, name: 'Ventas', timezone: 'America/Mexico_City', enable_email_collect: false)
      .tap { |i| create(:inbox_member, inbox: i, user: admin) }
  end
  let(:conversation) { create(:conversation, account: account, inbox: inbox, created_at: 2.hours.ago) }

  before do
    FileUtils.mkdir_p('tmp/soporte_bench')
    portal
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return(ENV.fetch('BENCH_KEY', 'sk-ensayo'))
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    Support::Investigator::Database.setup!
    # Lo normal de una empresa, para que la causa no sea lo único que hay.
    %w[Soporte Mostrador].each { |name| create(:inbox, account: account, name: name, timezone: 'America/Mexico_City') }
    create(:label, account: account, title: 'cliente')
    create(:automation_rule, account: account, name: 'Etiqueta cliente', actions: [{ action_name: 'add_label', action_params: ['cliente'] }])
    real ? connect : pretend
  end

  after(:all) { PlaticaBench.clean } # rubocop:disable RSpec/BeforeAfterAll

  def connect
    WebMock.disable_net_connect!(allow_localhost: true, allow: 'api.openai.com')
    PortalCommunity::SupportAnswer.prepend(PlaticaBench::DaliMeter)
    Support::Investigator::Model.prepend(PlaticaBench::ModelMeter)
  end

  # Ensayo: revisa, pide investigar, y el investigador lee una tabla y dice que no encontró la causa.
  def pretend
    use = lambda { |name, args|
      { 'role' => 'assistant', 'content' => nil,
        'tool_calls' => [{ 'id' => name, 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
    }
    turns = [use.call('support_check', checks: ['general'], problem: 'ensayo'), use.call('investigar_a_fondo', {}),
             { 'role' => 'assistant', 'content' => 'Revisé lo general.' }]
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) { { 'choices' => [{ 'message' => turns.shift }] } } # rubocop:disable RSpec/AnyInstance
    found = { causa: 'No se sabe', veredicto: 'sin_confirmar', seguridad: 'sin_causa', evidencia: [], fallas_al_repetir: nil, linea_que_falla: nil,
              descartado: [], siguiente: 'preguntar', que_hacer: 'Preguntar', para_el_cliente: 'No lo pude confirmar.' }
    steps = [[{ 'type' => 'function_call', 'call_id' => '1', 'name' => 'search_code', 'arguments' => { query: 'closed_all_day' }.to_json }],
             [{ 'type' => 'message', 'content' => [{ 'text' => found.to_json }] }]]
    allow_any_instance_of(Support::Investigator::Model).to receive(:call) { Support::Investigator::Model::Reply.new(items: steps.shift, cost: 0.0) } # rubocop:disable RSpec/AnyInstance
  end

  # ---- ayudas de los casos ----
  def moment(at) = at.is_a?(String) ? Time.zone.parse(at) : at

  def talk
    create(:conversation, account: account, inbox: inbox, contact: create(:contact, account: account)).tap do |chat|
      messages = yield(chat)
      chat.update_columns(created_at: messages.first.created_at) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def says(chat, text, at, type = :incoming, **)
    create(:message, account: account, inbox: chat.inbox, conversation: chat, message_type: type, content: text, created_at: moment(at), **)
  end

  def notice(chat, at) = says(chat, PlaticaBench::CLOSED, at, :template, sender: nil)

  def agent_two(sheet)
    agent = create(:tracking_template, account: account, name: 'Vendedor', engine: '2', motor2: sheet)
    agent.update_columns(created_at: 3.days.ago, updated_at: 3.days.ago) # rubocop:disable Rails/SkipsModelValidations
    create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation_id: conversation.id, status: 'active',
                              tracking_template: agent, created_at: 2.hours.ago)
  end

  def asks(text) = says(conversation, text, 1.hour.ago)

  def answers(text)
    says(conversation, text, 59.minutes.ago, :outgoing,
         content_attributes: { 'sentiment_auto_reply' => true, 'motor2' => { tools: [], events: [], sources: [] } })
  end

  def broke(klass, text, file, lines, **ids)
    code = PlaticaBench.copy.join(file).readlines
    frames = lines.map { |piece, name| "#{file}:#{code.index { |line| line.include?(piece) } + 1} #{name}" }
    SupportInternalError.store!({ account_id: account.id, level: 'error', error_class: klass, message: text, frames: frames, first_at: 1.hour.ago,
                                  app_version: GIT_HASH, fingerprint: SecureRandom.hex(16) }.merge(ids))
  end

  # El error del caso, en la copia; al terminar se quita.
  def with_bug(changes)
    before = changes.to_h { |file, _| [file, PlaticaBench.copy.join(file).read] }
    changes.each do |file, (good, bad)|
      raise "#{file} cambió" unless before[file].scan(good).one?

      PlaticaBench.copy.join(file).write(before[file].sub(good) { bad })
    end
    source = Support::Investigator::SourceCode.new(root: PlaticaBench.copy)
    allow(Support::Investigator::SourceCode).to receive(:new).and_return(source)
    yield
  ensure
    before.each { |file, text| PlaticaBench.copy.join(file).write(text) }
  end

  def person(role)
    return admin unless role

    create(:user, account: account, role: :agent, name: 'Luis Vega').tap do |user|
      account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |access| access.key == role })
      create(:inbox_member, inbox: inbox, user: user)
    end
  end

  # Ronda 5, gratis: la revisión que toca debe traer la causa; si no, la queja está mal armada.
  def rehearse(item)
    ask = item[:ask].respond_to?(:call) ? instance_exec(&item[:ask]) : item[:ask]
    args = instance_exec(&item[:check]).merge('problem' => ask)
    grant = Access::Grant.for(account.account_users.find_by(user: admin))
    tools = Assistant::Tools.new(account: account, user: admin, grant: grant, zone: ActiveSupport::TimeZone['America/Mexico_City'])
    found = tools.call('support_check', args)[:result]
    File.open(PlaticaBench.file('.causas'), 'a') { |out| out.puts("== #{item[:id]}\n#{JSON.pretty_generate(found)}") }
  end

  def pending = SupportInvestigation.where(delivered_at: nil).first
  def cause_given? = SupportSession.where(account: account).any? { |session| Support::AutoInvestigation.known_cause?(session) }

  # Lo que contestaría una persona: da el dato si se lo piden; si no, dice que sigue igual. Acepta que lo pasen.
  def next_line(reply, follow)
    # Una lambda: la persona hizo algo antes de contestar.
    return follow.shift.then { |line| line.respond_to?(:call) ? instance_exec(&line) : line } if follow.any?

    reply.choices.to_a.find { |choice| choice.match?(/\As[ií]\b|sigue igual/i) } || 'Sigue igual'
  end

  def converse(chat, user, item)
    follow = item[:follow].map { |text| text.respond_to?(:call) ? text : format(text, number: conversation.display_id) }
    text = item[:ask].respond_to?(:call) ? instance_exec(&item[:ask]) : item[:ask]
    (item[:turns] || 6).times do
      reply = PortalCommunity::ChatReply.new(portal: portal, chat: PortalChat.find(chat.id), user: user,
                                             zone: ActiveSupport::TimeZone['America/Mexico_City'])
                                        .answer(text)
      break if pending || CaseTicket.where(account: kontrolya).exists? || (cause_given? && !item[:insist] && follow.size < item[:follow].size)

      text = next_line(reply, follow)
    end
  end

  def report(id, item, chat, times)
    investigation = SupportInvestigation.order(:id).last
    said = chat.messages.reload.map do |m|
      "#{m.role == 'user' ? 'PERSONA' : 'DALI'}: #{m.content.squish}#{" [#{m.choices.join(' | ')}]" if m.choices.present?}"
    end
    notes = CaseTicket.where(account: kontrolya).order(:id).map do |t|
      "#{t.title}: #{t.case_events.internal_note.map do |e|
                       e.payload['content']
                     end.join("\n")}"
    end
    checks = SupportSession.where(account: account).order(:id).flat_map { |s| s.checks.map { |c| c.values_at('check', 'target', 'status').join(' · ') } }
    { id: id, checks: checks, want: item[:want], truth: item[:truth], said: said, seconds: times, usd: PlaticaBench.spent, leak: item[:secret] && said.grep(/\ADALI/).join.include?(item[:secret]),
      found: SupportSession.where(account: account).flat_map do |s|
               s.findings.reject do |f|
                 f['status'] == 'ok'
               end.map { |f| "#{f['status']} #{f['code']}" }
             end.uniq,
      investigation: investigation&.slice(:status, :verdict, :confidence, :stop_reason, :steps_count, :cost_usd), result: investigation&.result,
      steps: investigation&.steps.to_a.sort_by(&:id).map { |s| "#{s.status} #{s.tool} #{s.params.to_json.truncate(200)}" }, cases: notes }
  end

  chosen = ENV['BENCH_CASES'].to_s.split(',')
  PlaticaBench::CASES.select { |item| chosen.empty? || chosen.include?(item[:id]) }.each do |item|
    it "platica #{item[:id]}" do
      skip 'tope de gasto' if real && !PlaticaBench.room?
      with_bug(item[:bug] || {}) do
        instance_exec(&item[:setup])
        rehearse(item) if item[:check] && !real
        # Una regla que el sistema no aceptaría hace una queja que no puede existir (pasó con «empieza con»).
        raise 'regla imposible' unless account.automation_rules.all? { |rule| AutomationRules::ConditionValidationService.new(rule).perform }

        user = person(item[:role])
        chat = portal.portal_chats.create!(visitor_key: "u#{user.id}", user_id: user.id)
        started = Time.current
        converse(chat, user, item)
        talked = Time.current
        Support::InvestigateJob.perform_now(pending) if pending && ENV['BENCH_TALK_ONLY'].blank?
        times = { dali: (talked - started).round, investigador: (Time.current - talked).round }
        row = report(item[:id], item, chat, times)
        File.open(PlaticaBench.file('.jsonl'), 'a') { |out| out.puts(row.to_json) }
        expect(row[:said]).not_to be_empty
        # Sin investigación solo si la revisión normal ya trajo la causa.
        expect(row[:investigation]&.dig(:status) == 'finished' || cause_given?).to be(true) unless real
      end
    end
  end
end
