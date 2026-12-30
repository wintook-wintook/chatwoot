require 'rails_helper'

# docs/soporte_diagnostico_conversacion_plan.md: todo lo que tocó una conversación, y sus mensajes.
RSpec.describe Support::Checks::Conversation do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana') }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:channel_api, account: account).inbox.tap { |found| found.update!(name: 'Portal') } }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: nil) }

  def report(user = admin)
    grant = Access::Grant.for(account.account_users.find_by(user: user))
    described_class.new(account: account, user: user, grant: grant).call(conversation: "##{conversation.display_id}")
  end

  def message(type, content, **attrs)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, content: content, **attrs)
  end

  def finding(key, from = report) = from.findings.find { |item| item.code == "conversation.#{key}" }

  # Fallas conocidas, K6: sin la firma no se reconocía que ya estaba registrada.
  it 'el hallazgo del agente conserva la firma de una falla nuestra' do
    silent = Support::TurnReview.finding('ours.internal_error', 'fail', 'El sistema tuvo una falla', signature: 'KeyError|app/services/x.rb|call')
    check = instance_double(Support::Checks::AgentTurn, call: Support::Report.new(check: 'ai_agent', target: 'x', findings: [silent]))
    allow(Support::Checks::AgentTurn).to receive(:new).and_return(check)
    expect(report.findings.find { |item| item.code == silent.code }.signature).to eq(silent.signature)
  end

  it 'el cliente espera y nadie la tiene; quien no la ve no la revisa' do
    message(:incoming, 'Hola', created_at: 1.hour.ago)
    expect(finding('state').title).to include('abierta', 'sin asignar')
    expect(finding('waiting')).to have_attributes(status: 'warn', detail: include('nadie'))
    expect { report(agent) }.to raise_error(ArgumentError, /no la tiene a la vista/)
  end

  it 'sin agente IA es falla solo si nadie del equipo la lleva' do
    expect(report.findings.map(&:code)).to include('ai_agent.conversation.no_agent')
    conversation.update!(assignee: admin)
    expect(finding('by_people').status).to eq('ok')
  end

  it 'si viene de una campaña: su estado y qué pasó con este contacto' do
    campaign = TrackingCampaign.create!(account: account, name: 'Buen Fin', status: 'paused', inbox: inbox)
    tracking = ContactTracking.new(account: account, inbox: inbox, contact: conversation.contact, conversation: conversation,
                                   objective: 'Vender', status: 'failed', scheduled_for: 1.day.ago, tracking_campaign: campaign,
                                   last_error: 'Meta 131026: Message undeliverable')
    tracking.save!(validate: false)
    found = report
    expect(finding('campaign_contact_failed', found)).to have_attributes(status: 'fail', title: include('«Buen Fin»', 'no le llegó'))
    expect(found.findings.map(&:title)).to include(include('Campaña «Buen Fin»: Está en pausa'))
  end

  it 'automatizaciones: la que falló ahí y las que no se cumplieron; un agente no las ve' do
    rule = create(:automation_rule, account: account, name: 'Asigna', active: true)
    run = { 'at' => Time.current.iso8601, 'conversation_id' => conversation.id, 'result' => 'matched',
            'failures' => [{ 'action' => 'assign_team', 'error' => 'no existe' }] }
    allow(Support::AutomationLog).to receive(:read).with(rule.id).and_return([run])
    expect(finding('automation_failed')).to have_attributes(status: 'fail', title: include('«Asigna»'), detail: include('no existe'))

    create(:inbox_member, inbox: inbox, user: agent)
    expect(finding('automations_admin_only', report(agent))).to be_present
  end

  # docs/soporte_eficiente_plan.md F4: culpaba a la falta de agente IA.
  describe 'el embudo' do
    let(:account) { create(:account, locale: 'es') }
    let!(:board) do
      create(:kanban_type_process, account: account, process_name: 'Ventas').tap do |funnel|
        Kanban::FunnelTemplate.new(funnel).apply!
        funnel.update!(entry_inbox_ids: [create(:inbox, account: account).id])
      end
    end

    def asked(about, user = admin)
      grant = Access::Grant.for(account.account_users.find_by(user: user))
      described_class.new(account: account, user: user, grant: grant).call(conversation: conversation.display_id, about: about)
    end

    it 'si pregunta por él: por qué no entró, con su arreglo, y la falta de agente IA no es la causa' do
      found = asked('no entró a mi embudo de Ventas')
      expect(found.problems.find { |item| item.code == 'rules.funnel.no_board' })
        .to have_attributes(title: include('Embudo: ', '«Portal»'), fix: be_present)
      expect(found.problem_codes).not_to include('ai_agent.conversation.no_agent')
      expect(finding('by_people', found).detail).to include('No tiene que ver con entrar al embudo')
    end

    it 'si no pregunta por él: no estorba, y solo dice dónde está' do
      expect(asked('el agente contestó mal').findings.map(&:code)).not_to include(start_with('rules.funnel'))
      conversation.update!(kanban_type_process_id: board.id, kanban_process_id: board.kanban_processes.by_position.first.id)
      expect(asked('el agente contestó mal').findings.map(&:code).grep(/funnel/)).to eq(['rules.funnel.here'])
    end

    it 'si su rol no entra a Oportunidades, lo dice' do
      create(:inbox_member, inbox: inbox, user: agent)
      allow_any_instance_of(Access::Grant).to receive(:allowed?).and_return(false) # rubocop:disable RSpec/AnyInstance
      expect(finding('funnel_no_access', asked('no entró al embudo', agent)).status).to eq('unknown')
    end
  end

  it 'una parte que truena no tumba a las demás' do
    allow(Support::Checks::Channels).to receive(:new).and_raise(ActiveRecord::QueryCanceled)
    expect(finding('channel_unavailable').status).to eq('unknown')
    expect(finding('state')).to be_present
  end

  describe Support::ConversationLog do
    def log(**) = described_class.new(conversation).call(**)

    it 'dice quién mandó cada mensaje, si salió y su error, sin correos ni teléfonos' do
      message(:incoming, 'Soy ana@acme.com, tel +52 55 1234 5678')
      message(:outgoing, 'Va la info', sender: nil, content_attributes: { ai_agent: true, ai_agent_name: 'Sofía' })
      message(:outgoing, 'Te llamo', sender: admin, status: :failed, content_attributes: { external_error: 'algo raro' })
      lines = log
      expect(lines.pluck(:de)).to eq(['cliente', 'agente IA «Sofía»', 'Ana (equipo)'])
      expect(lines.first[:texto]).to eq('Soy [correo], tel [número]')
      expect(lines.last).to include(estado: 'NO SALIÓ', error: include('algo raro'))
    end

    it 'con el mensaje de la liga trae los de alrededor y lo marca' do
      messages = Array.new(25) { |index| message(:incoming, "m#{index}") }
      lines = log(message_id: messages[2].id)
      expect(lines.pluck(:texto)).to include('m0', 'm10')
      expect(lines.find { |line| line[:senalado] }[:texto]).to eq('m2')
      expect(log.size).to eq(20)
    end
  end
end
