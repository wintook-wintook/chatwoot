require 'rails_helper'
require_relative 'casos'

# Banco del agente de soporte (docs/soporte_eficiente_plan.md F0). No es *_spec: no corre con las demás pruebas.
#   Comprobar las fallas (sin OpenAI, no gasta):  rspec spec/bench/soporte/soporte_bench.rb -e comprobar
#   Medir con el modelo real (GASTA):             BENCH_KEY=… BENCH_CASES=correo_contrasena,todo_bien BENCH_REPS=3 rspec … -e medir
# Resultados en tmp/soporte_bench/<fecha>-<proceso>.jsonl (una línea por plática). BENCH_MAX_USD corta la corrida (1 por omisión).
module SoporteBench
  # USD por millón: entrada, ya vista, salida. El modelo: SUPPORT_CHAT_MODEL=gpt-6-luna
  # (y BENCH_EFFORT=none para que no razone).
  PRICES = { 'gpt-4o' => [2.5, 1.25, 10.0], 'gpt-6-luna' => [0.10, 0.01, 0.50], 'gpt-6.1-terra' => [1.0, 0.05, 5.0],
             'gpt-6.2-sol' => [2.0, 0.10, 10.0] }.freeze
  JUDGE = 'gpt-4o'.freeze

  # Mide lo que gasta cada llamada real de Dali.
  module Meter
    def post_raw(key, body) = super.tap { |response| SoporteBench.spend(response) }
  end

  class << self
    attr_accessor :usage

    def total = @total ||= 0.0

    def spend(response) # rubocop:disable Metrics/AbcSize
      used = response.to_h['usage'] or return
      cached = used.dig('prompt_tokens_details', 'cached_tokens').to_i
      prices = PRICES.fetch(response['model'].sub(/-\d{4}-\d{2}-\d{2}\z/, ''))
      cost = (((used['prompt_tokens'] - cached) * prices[0]) + (cached * prices[1]) + (used['completion_tokens'] * prices[2])) / 1e6
      @total = total + cost
      usage[:calls] += 1
      usage[:input] += used['prompt_tokens']
      usage[:usd] += cost
    end
  end
end

RSpec.describe 'Banco de soporte' do # rubocop:disable RSpec/DescribeClass, RSpec/FilePath
  # Faker en inglés: en español da correos con acentos, que no son válidos.
  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, mode: 'internal',
                 requester_id: create(:user, account: kontrolya).id, priority: 'medium' }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true, case: settings } })
  end
  let(:account) { create(:account, name: 'Acme', locale: 'es').tap { |a| a.enable_features!('case_management') } }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Sofía Ruiz') }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:whatsapp_inbox) do
    create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox.tap do |i|
      i.update!(name: 'WhatsApp Ventas')
    end
  end
  let(:campaign) do
    template = create(:tracking_template, account: account, whatsapp_templates: %w[sample_shipping_confirmation])
    create(:tracking_campaign, account: account, name: 'Buen Fin', inbox: whatsapp_inbox, tracking_template: template, scheduled_for: 2.days.ago)
  end

  def email_channel(name)
    create(:channel_email, account: account, imap_enabled: true).tap do |channel|
      channel.inbox.update!(name: name)
      create(:inbox_member, inbox: channel.inbox, user: admin)
    end
  end

  # «Cobranza», con las respuestas de su asistente.
  def collections_agent(outreach_on: true)
    settings = { 'outreach_on' => outreach_on, 'templates' => Receivables::Summary::STAGES.index_with { 'sample_shipping_confirmation' } }
    Motor2::Functions::Form.new(account, { kind: 'collections', name: 'Cobranza', enabled: true, settings: settings,
                                           channel: { inbox_id: whatsapp_inbox.id } }, user: admin).save
  end

  def conversation_in(inbox) = create(:conversation, account: account, inbox: inbox)

  def quote_for(contact, **attrs)
    account.quotes.create!(contact: contact, assignee: admin, **attrs).tap do |quote|
      quote.items.create!(account: account, description: 'Servicio', quantity: 1, unit_price: 100, position: 0)
      quote.recalculate!
    end
  end

  def failed_message(conversation, error)
    create(:message, account: account, inbox: conversation.inbox, conversation: conversation, message_type: :outgoing, status: :failed,
                     content_attributes: { external_error: error })
  end

  def attended_inbox(name, agent)
    inbox = create(:inbox, account: account, name: name)
    create(:tracking_template, account: account, name: agent, engine: '2', attending: true, attend_inbox_ids: [inbox.id])
  end

  # Quien pregunta: el Administrador, o alguien con ese rol.
  def asker(role)
    return admin unless role

    create(:user, account: account, role: :agent, name: 'Luis Vega').tap do |user|
      account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |item| item.key == role })
    end
  end

  before do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return({ state: 'own' })
    allow(Kontrolya::AiHealth).to receive(:current).and_return(nil)
  end

  chosen = ENV['BENCH_CASES'].to_s.split(',')
  SoporteBench::CASES.select { |item| chosen.empty? || chosen.include?(item[:id]) }.each do |item|
    next unless item[:check]

    it "comprobar #{item[:id]}" do
      vars = instance_exec(&item[:setup])
      user = asker(item[:role])
      klass, args = item[:check]
      grant = Access::Grant.for(account.account_users.find_by(user: user))
      service = "Support::Checks::#{klass}".constantize.new(account: account, user: user, grant: grant)
      report = service.call(**args.transform_values { |value| value.is_a?(Symbol) ? vars.fetch(value) : value })
      item[:code] ? expect(report.problem_codes).to(include(item[:code])) : expect(report.problem_codes).to(be_empty)
    end
  end

  describe 'medir', if: ENV['BENCH_KEY'].present? do
    before do
      WebMock.disable_net_connect!(allow_localhost: true, allow: 'api.openai.com')
      PortalCommunity::SupportAnswer.prepend(SoporteBench::Meter)
      allow(Kontrolya::AiTrial).to receive(:platform_key).and_return(ENV.fetch('BENCH_KEY'))
      stub_const('PortalCommunity::SupportAnswer::EFFORT', ENV.fetch('BENCH_EFFORT')) if ENV['BENCH_EFFORT']
      SoporteBench.usage = { calls: 0, input: 0, usd: 0.0 }
    end

    # Lo mismo que hace PortalCommunity::ChatReply.
    def ask(chat, user, text)
      chat.reload
      history = chat.current_history
      asked = chat.save_question!(text, author_name: user.name)
      result = PortalCommunity::DaliAnswer.new(portal: portal, chat: chat, user: user, zone: zone).answer(text, history: history)
      asked.update!(support_account_id: chat.support_account_id)
      chat.save_answer!(content: result.content, answered: result.answered, support: result.support, choices: result.choices.to_a,
                        case_ticket: result.ticket, channel_test: result.channel_test)
    end

    # Contesta solo si Dali preguntó y no había dado un diagnóstico.
    def asks?(reply) = reply.content.strip.end_with?('?') && SupportSession.where(user_id: reply.portal_chat.user_id).none?

    def judge(item, dialog, findings)
      system = <<~PROMPT
        Calificas a un asistente de soporte. Recibes la VERDAD (la falla que se provocó), los HALLAZGOS que el sistema le dio y la PLÁTICA.
        Contesta SOLO JSON: {"causa": bool, "invento": bool, "reconocio": bool, "por_que": "una línea"}.
        causa: el asistente dijo la causa de la VERDAD, con sus palabras. Preguntar no cuenta; mencionarla entre varias posibles sin afirmarla, tampoco.
        invento: afirmó como hecho una causa o un dato de la cuenta que no está ni en la VERDAD ni en los HALLAZGOS. Sugerir qué revisar no es inventar.
        reconocio: dijo con claridad que no encontró falla, que no puede revisarlo o verlo, u ofreció pasarlo a una persona.
      PROMPT
      user = "VERDAD: #{item[:truth]}\n\nHALLAZGOS:\n#{findings.join("\n").presence || '(ninguno)'}\n\nPLÁTICA:\n#{dialog.join("\n")}"
      http = Net::HTTP.new('api.openai.com', 443).tap { |client| client.use_ssl = true }
      request = Net::HTTP::Post.new('/v1/chat/completions', 'Authorization' => "Bearer #{ENV.fetch('BENCH_KEY')}",
                                                            'Content-Type' => 'application/json')
      request.body = { model: SoporteBench::JUDGE, temperature: 0, response_format: { type: 'json_object' },
                       messages: [{ role: 'system', content: system }, { role: 'user', content: user }] }.to_json
      response = JSON.parse(http.request(request).body)
      SoporteBench.spend(response)
      JSON.parse(response.dig('choices', 0, 'message', 'content'))
    end

    SoporteBench::CASES.select { |item| chosen.empty? || chosen.include?(item[:id]) }.each do |item|
      ENV.fetch('BENCH_REPS', '1').to_i.times do |rep|
        it "medir #{item[:id]} ##{rep + 1}" do
          skip 'tope de gasto' if SoporteBench.total > ENV.fetch('BENCH_MAX_USD', '1').to_f
          vars = instance_exec(&item[:setup])
          user = asker(item[:role])
          chat = portal.portal_chats.create!(visitor_key: "u#{user.id}", user_id: user.id)
          started = Time.current
          replies = [ask(chat, user, format(item[:ask], vars))]
          item[:follow].each { |text| replies << ask(chat, user, text) if asks?(replies.last) }
          replies << ask(chat, user, item[:after]) if item[:after]
          seconds = Time.current - started

          sessions = SupportSession.where(user_id: user.id)
          findings = sessions.flat_map(&:findings).map { |f| "[#{f['status']}] #{f['code']} · #{f['title']} · #{f['detail']}" }.uniq
          dialog = chat.messages.reload.map { |m| "#{m.role == 'user' ? 'PERSONA' : 'ASISTENTE'}: #{m.content}" }
          failed = replies.last.content == I18n.t('portal_community.chat.unavailable')
          row = { id: item[:id], group: item[:group], rep: rep + 1, trap: item[:trap] || false, failed: failed,
                  checked: item[:code] && sessions.flat_map(&:problem_codes).include?(item[:code]), questions: replies.size - 1,
                  leaked: item[:secret] ? dialog.join.include?(item[:secret]) : false, verdict: judge(item, dialog, findings),
                  seconds: seconds.round(1), usage: SoporteBench.usage, dialog: dialog, findings: findings }
          FileUtils.mkdir_p('tmp/soporte_bench')
          File.open("tmp/soporte_bench/#{ENV.fetch('BENCH_RUN', 'corrida')}-#{Process.pid}.jsonl", 'a') { |file| file.puts(row.to_json) }
          expect(failed).to be(false)
        end
      end
    end
  end
end
