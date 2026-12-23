require 'rails_helper'

# docs/agente_soporte_plan.md F5 (capa ① agente IA): «mi agente IA no contesta».
RSpec.describe Support::Checks::AiAgent do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:courtesy) { { state: 'own' } }
  let(:health) { nil }

  def grant_for(user) = Access::Grant.for(account.account_users.find_by(user: user))

  def check(user = admin, **) = described_class.new(account: account, user: user, grant: grant_for(user), zone: zone).call(**)

  def codes(report) = report.findings.map(&:code)

  def finding(report, code) = report.findings.find { |item| item.code == code }

  before do
    allow(Kontrolya::AiCourtesy).to receive(:courtesy).and_return(courtesy)
    allow(Kontrolya::AiHealth).to receive(:current).and_return(health)
  end

  context 'when OpenAI has no credits' do
    let(:health) { { 'cause' => 'no_credits' } }

    it 'sin saldo en OpenAI va primero, con qué hacer y dónde' do
      ai = check.findings.first
      expect(ai).to have_attributes(code: 'ai_agent.ai.no_credits', status: 'fail', where: 'Ajustes › Integraciones › OpenAI')
      expect(ai.action).to include('Recarga saldo')
    end
  end

  context 'when the courtesy AI ended' do
    let(:courtesy) { { state: 'used' } }

    it 'cortesía terminada y sin OpenAI conectado' do
      expect(check.findings.first).to have_attributes(code: 'ai_agent.ai.courtesy_ended', status: 'fail')
    end
  end

  it 'la conversación sin agente: ni bandeja atendida ni automatización' do
    report = check(conversation_id: conversation.display_id)
    expect(report.target).to eq("Conversación ##{conversation.display_id}")
    expect(finding(report, 'ai_agent.conversation.no_agent')).to have_attributes(status: 'fail', detail: include('«Ventas»'))
  end

  it 'quién atiende cada bandeja: el agente 2.0 prendido y la automatización 1.0 (con o sin condición de bandeja)' do
    two = create(:tracking_template, account: account, name: 'Vendedor', engine: '2', attending: true, attend_inbox_ids: [inbox.id])
    one = create(:tracking_template, account: account, name: 'Cobranza')
    create(:automation_rule, account: account, event_name: 'conversation_created', active: true,
                             conditions: [{ 'attribute_key' => 'inbox_id', 'filter_operator' => 'equal_to', 'values' => [inbox.id] }],
                             actions: [{ 'action_name' => 'assign_tracking_template', 'action_params' => [one.id] }])
    other = create(:inbox, account: account, name: 'Soporte')

    titles = check(inbox_id: inbox.id).findings.map(&:title)
    expect(titles).to include('«Ventas»: la atiende «Vendedor»', '«Ventas»: se asigna con una automatización «Cobranza»')
    expect(finding(check(inbox_id: other.id), 'ai_agent.inbox.nobody').status).to eq('warn')
    expect(two).to be_present
  end

  it 'el agente con <PENDIENTE:> sin llenar no contesta' do
    template = create(:tracking_template, account: account, name: 'Vendedor', engine: '2', attending: true, attend_inbox_ids: [inbox.id])
    allow(ContactTrackings::PendingSetup).to receive(:blocked?).and_call_original
    allow(ContactTrackings::PendingSetup).to receive(:blocked?).with(template).and_return(true)
    allow(ContactTrackings::PendingSetup).to receive(:labels).and_return('Horario')

    pending = finding(check(conversation_id: conversation.display_id), 'ai_agent.agent.pending_setup')
    expect(pending).to have_attributes(status: 'fail', detail: 'Le falta: Horario.', where: 'Agentes IA › «Vendedor»')
  end

  it 'lo que calla a la IA: campaña, seguimiento 2.0 en pausa, terminado o una persona que ya escribió' do
    template = create(:tracking_template, account: account, name: 'Vendedor', engine: '2')
    tracking = create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation_id: conversation.id,
                                         tracking_template: template, status: 'paused')
    expect(codes(check(conversation_id: conversation.display_id))).to include('ai_agent.conversation.paused')

    tracking.update_columns(status: 'cancelled') # rubocop:disable Rails/SkipsModelValidations
    expect(finding(check(conversation_id: conversation.display_id), 'ai_agent.conversation.ended').title).to include('se canceló')

    allow(TrackingCampaign).to receive(:silences_conversation?).and_return(true)
    expect(codes(check(conversation_id: conversation.display_id))).to include('ai_agent.conversation.campaign_paused')
  end

  it 'el último mensaje: contestado con su traza o sin respuesta' do
    incoming = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, created_at: 1.hour.ago)
    expect(finding(check(conversation_id: conversation.display_id), 'ai_agent.conversation.unanswered').title)
      .to include('no tuvo respuesta')

    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, created_at: incoming.created_at + 20,
                     content_attributes: { 'traza' => { 'ruta' => { 'nombre' => 'Precios' }, 'camino' => 'ia' } })
    replied = finding(check(conversation_id: conversation.display_id), 'ai_agent.conversation.replied')
    expect(replied.detail).to include('Ruta: Precios', 'Contestó: ia')
  end

  it 'solo lo que la persona ve' do
    expect { check(agent, conversation_id: conversation.display_id) }.to raise_error(ArgumentError, /no la tienes a la vista/)
    expect { check(agent, inbox_id: inbox.id) }.to raise_error(ArgumentError)
    expect(check(agent).findings.map(&:code)).to eq(%w[ai_agent.ai.own])
  end
end
