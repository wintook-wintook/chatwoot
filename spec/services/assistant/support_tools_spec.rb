require 'rails_helper'

# docs/agente_soporte_plan.md F8: Dali revisa «algo no me funciona» y aprende lo que funcionó.
RSpec.describe Assistant::SupportTools do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:tools) do
    Assistant::Tools.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin)),
                         zone: ActiveSupport::TimeZone['America/Mexico_City']).tap { |t| t.turn = { question: 'no me llegan los mensajes' } }
  end

  def run(name, args) = tools.call(name, args)

  before do
    create(:inbox, account: account, name: 'Ventas')
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
    allow(ActionMailer::Base).to receive(:delivery_method).and_return(:smtp)
  end

  it 'está entre las funciones de Dali, y «no me llega…» ya no obliga a buscar guías' do
    names = Assistant::Tools.definitions.map { |definition| definition.dig(:function, :name) }
    expect(names).to include('support_check', 'support_try_record', 'support_close')
    expect(tools.tool_choice).to eq('auto')
  end

  it 'revisa, abre la sesión con lo que escribió, la reusa y sugiere revisar a fondo la que tiene problema' do
    allow_any_instance_of(Channel::Email).to receive(:reauthorization_required?).and_return(true) # rubocop:disable RSpec/AnyInstance
    create(:channel_email, account: account) # una bandeja que pide reconectar
    outcome = run('support_check', { 'checks' => %w[channel system bogus] })

    session = SupportSession.find(outcome[:result][:session_id])
    expect(session).to have_attributes(problem: 'no me llegan los mensajes', topic: 'channel', user: admin, source: 'panel')
    expect(outcome[:result][:reports].pluck('check')).to eq(%w[channel system])
    expect(outcome[:suggestions].first).to start_with('Revisa a fondo «')

    again = run('support_check', { 'checks' => ['channel'], 'inbox' => 'ventas', 'session_id' => session.id })
    expect(again[:result][:session_id]).to eq(session.id)
    expect(again[:result][:reports].first['target']).to eq('Ventas')
  end

  # docs/dali_terceros_y_correo_plan.md §9
  it 'si nombró el tipo de canal y solo tiene uno, lo revisa a fondo; con dos, el vistazo' do
    create(:channel_email, account: account).inbox.update!(name: 'Soporte')
    look = lambda { |question|
      tools.turn = { question: question }
      run('support_check', { 'checks' => ['channel'] })[:result][:reports].first['target']
    }
    expect(look.call('mi bandeja de gmail no lee los correos')).to eq('Soporte')
    expect(look.call('no me llegan los mensajes')).to eq('Tus bandejas')
    create(:channel_email, account: account)
    expect(look.call('mi correo no lee')).to eq('Tus bandejas')
  end

  # Tercera medición: «mis plantillas ya no salen por whatsapp» solo revisó las reglas de campañas.
  it 'si lo que sale no explica nada y se sabe cuál canal es, también revisa el canal' do
    create(:channel_email, account: account).inbox.update!(name: 'Soporte')
    look = lambda { |question, args = {}|
      tools.turn = { question: question }
      run('support_check', { 'checks' => ['message'] }.merge(args))[:result][:reports].pluck('check')
    }
    expect(look.call('mis avisos ya no salen por correo')).to eq(%w[message channel])
    expect(look.call('mis avisos ya no salen por correo', 'checks' => ['module_rules'], 'rules_module' => 'tickets').last).to eq('channel')
    expect(look.call('quiero conectar mi correo', 'checks' => ['email_setup'])).not_to include('channel')
    expect(look.call('mis avisos ya no salen')).to eq(%w[message])
    expect(look.call('mis avisos ya no salen por correo', 'inbox' => 'no existe')).to eq(%w[message])
    talk = create(:conversation, account: account, inbox: Inbox.find_by(name: 'Soporte'))
    create(:message, account: account, conversation: talk, inbox: talk.inbox, message_type: :outgoing, status: :failed, external_error: 'x')
    expect(look.call('mis avisos ya no salen por correo')).to eq(%w[message])
  end

  # docs/soporte_eficiente_plan.md F4: rechazaba justo la bandeja que no ve.
  describe 'permission: la bandeja que no ve' do
    let(:agent) { create(:user, account: account, role: :agent) }

    def codes(question, args = {})
      grant = Access::Grant.for(account.account_users.find_by(user: agent))
      mine = Assistant::Tools.new(account: account, user: agent, grant: grant, zone: Time.zone).tap { |t| t.turn = { question: question } }
      report = mine.call('support_check', { 'checks' => ['permission'] }.merge(args))[:result][:reports].first
      report['error'] || report['findings'].pluck('code')
    end

    it 'dice que no está en ella, la mande el modelo o no' do
      expect(codes('no la veo', 'inbox' => 'ventas').first).to eq('permission.inbox.not_member')
      expect(codes('no veo las conversaciones de la bandeja Ventas').first).to eq('permission.inbox.not_member')
    end

    it 'no la deduce si no habla de bandejas, ni enseña una por un pedazo de su nombre' do
      expect(codes('no me deja ver mis ventas')).not_to include('permission.inbox.not_member')
      expect(codes('no veo la bandeja', 'inbox' => 'vent')).to include('No encontré la bandeja «vent»')
    end
  end

  it 'una revisión que se niega no tumba a las demás' do
    outcome = run('support_check', { 'checks' => %w[channel system], 'inbox' => 'No existe' })
    expect(outcome[:result][:reports]).to all(include('check' => be_present))
    expect(outcome[:result][:reports].first).to eq('check' => 'channel', 'error' => 'No encontré la bandeja «No existe» entre las tuyas.')
  end

  it 'una revisión que truena o se tarda: lo dice y las demás siguen' do
    allow(Support::Checks::Channels).to receive(:new).and_raise(ActiveRecord::QueryCanceled)
    reports = run('support_check', { 'checks' => %w[channel system] })[:result][:reports]
    expect(reports.first['error']).to start_with('No se pudo hacer esta revisión')
    expect(reports.last).to include('check' => 'system', 'status' => be_present)
  end

  describe '«revisa los canales de WhatsApp que tengo»' do
    before do
      ['4508 - Kontrolya WhatsApp', 'Whatsapp', 'Soporte'].each do |name|
        channel = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false)
        channel.inbox.update!(name: name)
      end
    end

    it 'aunque la IA mande el canal como bandeja, trae todas las de WhatsApp con su total' do
      tools.turn = { question: 'revisa los canales de whatsapp que tengo' }
      report = run('support_check', { 'checks' => ['channel'], 'inbox' => 'WhatsApp' })[:result][:reports].first
      expect(report).to include('target' => 'Tus bandejas', 'total' => 3)
      expect(report['findings'].pluck('title')).to all(end_with('(WhatsApp)'))
    end

    it 'el WhatsApp de Twilio también cuenta' do
      create(:channel_twilio_sms, account: account, medium: :whatsapp).inbox.update!(name: 'Twilio')
      tools.turn = { question: 'revisa los canales de whatsapp que tengo' }
      report = run('support_check', { 'checks' => ['channel'] })[:result][:reports].first
      expect(report['findings'].pluck('title')).to include('«Twilio» (WhatsApp por Twilio)')
      expect(report['total']).to eq(4)
    end

    it 'si no hay de ese canal lo dice, y no ofrece revisar las de otro' do
      tools.turn = { question: '¿qué canales de telegram tengo?' }
      outcome = run('support_check', { 'checks' => ['channel'] })
      expect(outcome[:result][:reports].first['findings'].pluck('title')).to eq(['No tiene bandejas de Telegram a la vista'])
      expect(outcome[:suggestions]).to be_empty
    end

    it 'con el nombre entre comillas (el botón «Revisa a fondo») sí es esa bandeja' do
      tools.turn = { question: 'Revisa a fondo «Whatsapp»' }
      report = run('support_check', { 'checks' => ['channel'], 'inbox' => 'Whatsapp' })[:result][:reports].first
      expect(report['target']).not_to eq('Tus bandejas')
    end
  end

  it 'el vistazo trae todas las bandejas, no solo las primeras 14' do
    tools.turn = { question: '¿qué bandejas tengo?' }
    create_list(:channel_api, 15, account: account)
    report = run('support_check', { 'checks' => ['channel'] })[:result][:reports].first
    expect(report['total']).to eq(16)
    expect(report['findings'].size).to eq(16)
  end

  it 'lo que funcionó se aprende y a la siguiente empresa se le sugiere' do
    first = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]
    rejected = Support::Finding.new(code: 'channel.email.imap_auth', status: 'fail', title: 'Contraseña rechazada',
                                    action: 'Usa una contraseña de aplicación.')
    SupportSession.find(first).record!(Support::Report.new(check: 'channel', findings: [rejected]))
    expect(run('support_close', { 'session_id' => first, 'outcome' => 'worked', 'finding_code' => 'channel.email.imap_auth' })[:result])
      .to eq(ok: true, status: 'resolved')
    solution = SupportSolution.last
    expect(solution).to have_attributes(source: 'catalog', status: 'approved')

    other = SupportSession.open!(account: create(:account), problem: 'no llegan correos', topic: 'screen')
    other.record!(Support::Report.new(check: 'channel',
                                      findings: [Support::Finding.new(code: 'channel.email.imap_auth',
                                                                      status: 'fail', title: 'x')]))
    expect(other.suggestions.map(&:id)).to eq([solution.id])
  end

  it 'la sugerida que no sirvió y el que ya no quiere seguir' do
    session_id = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]
    session = SupportSession.find(session_id)
    solution = SupportSolution.create!(topic: 'screen', signature: 'screen|x', codes: ['x'], title: 'Algo', steps: 'Pasos', source: 'catalog',
                                       status: 'approved')
    session.update!(suggested_solution_ids: [solution.id])

    run('support_close', { 'session_id' => session_id, 'outcome' => 'not_worked', 'solution_id' => solution.id })
    expect(solution.reload.failed_count).to eq(1)
    expect(session.reload.status).to eq('open')

    run('support_close', { 'session_id' => session_id, 'outcome' => 'gave_up', 'note' => 'luego veo' })
    expect(session.reload).to have_attributes(status: 'unresolved', resolution: 'luego veo')
    expect(run('support_close', { 'session_id' => session_id, 'outcome' => 'gave_up' })[:result][:error]).to include('revisión abierta')
  end

  it 'probar a guardar sin guardar' do
    create(:contact, account: account, email: 'ya@existe.com')
    outcome = run('support_try_record', { 'kind' => 'contact', 'fields' => { 'name' => 'Ana', 'email' => 'ya@existe.com' } })
    expect(outcome[:result][:report]['findings'].first['status']).to eq('fail')
    expect(Contact.where(email: 'ya@existe.com').count).to eq(1)
  end

  # F10 (D6): ofrecer el caso, levantarlo cuando dice que sí, y el automático por falla nuestra.
  describe 'caso a soporte' do
    let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }

    before do
      create(:user, account: kontrolya, role: :administrator)
      create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] })
    end

    it 'ofrece con botones y, cuando dice que sí, lo levanta aunque no traiga el número de revisión' do
      session_id = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]
      offer = run('support_offer_case', { 'session_id' => session_id })
      expect(offer[:suggestions]).to eq([Assistant::SupportCaseTools::CASE_YES, Assistant::SupportCaseTools::CASE_NO])

      done = run('support_escalate', { 'note' => 'urge' })[:result]
      expect(done).to include(ok: true, raised: true, tell_user: include(admin.email))
      expect(SupportSession.find(session_id).case_ticket.account_id).to eq(kontrolya.id)
      expect(tools.support_final_suggestions(['Otra', Assistant::SupportCaseTools::CASE_YES])).to eq(['Otra'])
    end

    it 'con una falla nuestra, support_check lo levanta solo y lo dice' do
      allow(Sidekiq::ProcessSet).to receive(:new).and_return([])
      result = run('support_check', { 'checks' => ['system'] })[:result]
      expect(result[:auto_case]).to include(raised: true, tell_user: include('falla nuestra'))
      expect(SupportSession.find(result[:session_id]).status).to eq('escalated')

      expect { expect(run('support_offer_case', {})[:result]).to include(already_raised: true) }.not_to change(CaseTicket, :count)
    end
  end

  # F11 (prueba real en dev): lo que se deduce de lo que escribió, sin depender de que la IA lo mande.
  describe 'lo que se deduce de lo que escribió' do
    def overview(name, kind) = Support::Finding.new(code: 'channel.x.overview', status: 'warn', title: "«#{name}» (#{kind})")

    it 'los correos del sistema solo cuando el problema va de eso' do
      allow(ActionMailer::Base).to receive(:delivery_method).and_return(:sendmail)
      allow(File).to receive(:executable?).and_call_original
      allow(File).to receive(:executable?).with(Support::Checks::System::SENDMAIL).and_return(false)
      codes = lambda { |problem|
        run('support_check', { 'checks' => ['system'], 'problem' => problem })[:result][:reports].first['findings'].pluck('code')
      }

      expect(codes.call('no me llegan los correos a mi bandeja')).not_to include('system.mail.not_configured')
      expect(codes.call('no me llegan las invitaciones')).to include('system.mail.not_configured')
    end

    it 'revisa la campaña que nombró aunque la IA no la mande' do
      create(:tracking_campaign, account: account, name: 'Promo Navidad')
      report = run('support_check', { 'checks' => ['campaign'], 'problem' => 'mi campaña promo navidad no envía' })[:result][:reports].first
      expect(report['target']).to include('Promo Navidad')
    end

    it 'revisa la automatización que nombró aunque la IA no la mande' do
      create(:automation_rule, account: account, name: 'Bienvenida Ventas', event_name: 'conversation_created')
      report = run('support_check', { 'checks' => ['automation'], 'problem' => 'mi automatización bienvenida ventas no hizo nada' })
      expect(report[:result][:reports].first['target']).to eq('Automatización «Bienvenida Ventas»')
    end

    it 'las reglas de un módulo: va a la revisión de ese módulo con su registro (F18)' do
      conversation = create(:conversation, account: account)
      report = run('support_check', { 'checks' => ['module_rules'], 'rules_module' => 'surveys', 'conversation' => conversation.display_id,
                                      'problem' => 'no se mandó la encuesta' })[:result][:reports].first
      expect(report['target']).to eq("La encuesta de la conversación ##{conversation.display_id}")

      wrong = run('support_check', { 'checks' => ['module_rules'], 'rules_module' => 'otro', 'problem' => 'x' })[:result][:reports].first
      expect(wrong['error']).to include('tickets, portal, funnel, calls, surveys')
    end

    # docs/soporte_eficiente_plan.md F5
    it 'si la conversación no la ve, dice por qué; y lo que esconde la lista o el programado, si pregunta por eso' do
      conversation = create(:conversation, account: account)
      ask = lambda do |on, problem|
        on.call('support_check', { 'checks' => ['conversation'], 'conversation' => conversation.display_id, 'problem' => problem })[:result][:reports]
          .first['findings'].pluck('code')
      end
      agent = create(:user, account: account, role: :agent)
      others = Assistant::Tools.new(account: account, user: agent, grant: Access::Grant.for(account.account_users.find_by(user: agent)),
                                    zone: Time.zone).tap { |t| t.turn = { question: 'x' } }
      expect(ask.call(others, 'mira esa conversación')).to eq(['visibility.conversation.not_in_inbox'])

      expect(ask.call(tools, 'no me aparece en la lista')).to include('visibility.conversation.visible')
      expect(ask.call(tools, 'no salió el mensaje programado')).to include('scheduled.none')
      expect(ask.call(tools, 'la IA no contesta')).not_to include(a_string_starting_with('visibility.').or(a_string_starting_with('scheduled.')))
    end

    it 'si lo que no ve es una bandeja, revisa su acceso aunque la IA lo mande como filtro (F5)' do
      inbox = create(:inbox, account: account, name: 'WhatsApp Ventas')
      agent = create(:user, account: account, role: :agent)
      others = Assistant::Tools.new(account: account, user: agent, grant: Access::Grant.for(account.account_users.find_by(user: agent)),
                                    zone: Time.zone).tap { |t| t.turn = { question: 'no veo las conversaciones de la bandeja WhatsApp Ventas' } }
      ask = -> { others.call('support_check', { 'checks' => ['visibility'], 'view' => 'WhatsApp Ventas' })[:result][:reports].first }
      expect(ask.call).to include('check' => 'permission', 'status' => 'fail')
      create(:inbox_member, inbox: inbox, user: agent)
      expect(ask.call['status']).to eq('ok')
    end

    it 'tras «Sigue igual», lo ya explicado llega sin pasos; lo nuevo, completo (F5)' do
      create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false)
      args = { 'checks' => %w[channel], 'problem' => 'no me llegan' }
      code = run('support_check', args)[:result][:reports].first['findings'].first['code']
      expect(run('support_check', args)[:result]).not_to have_key(:still_note)

      tools.support_told = [code]
      result = run('support_check', args)[:result]
      told, fresh = result[:reports].first['findings'].partition { |item| item['ya_explicado'] }
      expect(told.flat_map(&:keys).uniq).to match_array(%w[code status title ya_explicado])
      expect(fresh.pluck('code')).not_to include(code)
      expect(result[:still_note]).to include('pregúntale')
    end

    it 'el cliente de la cartera que nombró, y la red general (F5)' do
      account.receivable_customers.create!(external_key: 'C-1', name: 'Grúas del Norte')
      args = { 'checks' => ['module_rules'], 'rules_module' => 'collections', 'problem' => 'no le cobró a grúas del norte' }
      expect(run('support_check', args)[:result][:reports].first['target']).to eq('«Grúas del Norte» en Cobranza')

      general = run('support_check', { 'checks' => ['general'], 'problem' => 'ayer servía' })[:result][:reports].first
      expect(general['findings'].first['code']).to eq('general.nothing_found')
    end

    it 'el filtro que nombró aunque la IA no lo mande (F5)' do
      create(:custom_filter, account: account, user: admin, name: 'Mis urgentes', filter_type: :contact)
      report = run('support_check', { 'checks' => ['visibility'], 'problem' => 'mi filtro mis urgentes sale vacío' })[:result][:reports].first
      expect(report['target']).to eq('El filtro «Mis urgentes»')
    end

    it 'una cotización por su folio, aunque la IA la mande como algo que no aparece (F8)' do
      quote = account.quotes.create!(contact: create(:contact, account: account, name: 'Mario'), assignee: admin)
      args = { 'checks' => ['visibility'], 'problem' => "no encuentro la cotización #{quote.folio.downcase}" }
      expect(run('support_check', args)[:result][:reports].first['target']).to eq("La cotización #{quote.folio}")

      Assistant::SupportMoreChecks::SUPPORT_MODULE_RULES.slice('quotes', 'contracts', 'client_portal', 'drive', 'field').each_key do |key|
        report = run('support_check', { 'checks' => ['module_rules'], 'rules_module' => key, 'problem' => 'x' })[:result][:reports].first
        expect(report).to include('check' => 'module_rules'), key
      end
    end

    it 'los botones «Revisa a fondo» son del canal que nombró' do
      reports = [Support::Report.new(check: 'channel',
                                     findings: [overview('Ventas', 'Correo'), overview('Bot', 'Telegram'),
                                                overview('Wa', 'WhatsApp')])]
      expect(tools.send(:support_suggestions, reports, { 'problem' => 'no me funciona WhatsApp' })).to eq(['Revisa a fondo «Wa»'])
      expect(tools.send(:support_suggestions, reports, { 'problem' => 'no estoy online' }).size).to eq(3)
      only = tools.send(:support_only_named_channel, reports.first, { 'problem' => 'no me llegan los correos' })
      expect(only.findings.map(&:title)).to eq(['«Ventas» (Correo)'])
    end

    it 'un session_id inventado no manda al caso de otra revisión: usa la abierta' do
      escalated = SupportSession.open!(account: account, user: admin, problem: 'otra cosa')
      escalated.update!(status: 'escalated', closed_at: Time.current)
      open_id = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]

      run('support_close', { 'session_id' => escalated.id, 'outcome' => 'gave_up' })
      expect(SupportSession.find(open_id).status).not_to eq('open')
      expect(escalated.reload.status).to eq('escalated')
    end
  end
end
