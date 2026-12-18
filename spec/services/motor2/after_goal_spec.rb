# frozen_string_literal: true

require 'rails_helper'

# Generar citas (2026-12-18): después de agendar o de «Tengo dudas», si el cliente escribe, la IA le contesta sus dudas
# sabiendo lo que ya pasó, y el seguimiento vuelve a quedar como estaba. OpenAI no se llama (Motor2::Runner#complete).
RSpec.describe Motor2::AfterGoal do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Kareli') }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:seller) { Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true, settings: {} }, user: admin).save }
  let(:contact) { create(:contact, account: account, name: 'Mario López', email: 'mario@ejemplo.com') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:seen) { [] }

  def campaign(kind)
    brief = TrackingCampaigns::Motor2Brief.brief('kind' => kind, 'offer_goal' => 'appointment', 'offer_what' => 'Demostración')
    account.tracking_campaigns.create!(name: 'Demo', engine: '2', status: 'running', tracking_template: seller, inbox: inbox, user: admin,
                                       scheduled_for: 2.days.ago, brief: brief, touches: { 'attempts' => 1 })
  end

  def tracking(kind = 'appointments', status: 'objective_met', outcome: 'Cita martes 22 de diciembre, 09:00')
    ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: campaign(kind),
                            conversation: conversation, scheduled_for: 1.minute.from_now, status: status, max_attempts: 1,
                            attempt_count: 1, objective: 'Agendar una cita', outcome: outcome)
  end

  def incoming(text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text, sender: contact)
  end

  before do
    create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow(TrackingCampaigns::ProspectClassifier).to receive(:call)
    allow_any_instance_of(Motor2::Runner).to receive(:complete) do |_runner, messages| # rubocop:disable RSpec/AnyInstance
      seen << messages
      { 'role' => 'assistant', 'content' => 'Kontrolya es un CRM con agentes de IA.' }
    end
  end

  it 'después de agendar en Generar citas contesta sus dudas, sabe que ya agendó y vuelve a quedar logrado' do
    item = tracking
    described_class.mark!(item, note: 'Ya agendó su cita: martes 22 de diciembre, 09:00 con Kareli.')
    Motor2::ReplyJob.perform_now(incoming('¿Qué hacen?').id)
    expect(conversation.messages.outgoing.where(private: false).last&.content).to start_with('Kontrolya es un CRM con agentes de IA.')
    expect(seen.first.last[:content]).to include('Ya agendó su cita').and include('No le ofrezcas otra cita')
    expect(item.reload.status).to eq('objective_met')
  end

  it 'después de «Tengo dudas» contesta y el seguimiento sigue pausado' do
    item = tracking(status: 'paused', outcome: 'handed_off')
    described_class.mark!(item, note: 'Pidió que lo contacte una persona.')
    Motor2::ReplyJob.perform_now(incoming('¿Tiene costo?').id)
    expect(conversation.messages.outgoing.where(private: false).count).to eq(1)
    expect(item.reload.status).to eq('paused')
  end

  it 'solo en Generar citas: en otra campaña con cita no se marca' do
    expect(described_class.booking_kind?(tracking('offer'))).to be(false)
    expect(described_class.booking_kind?(tracking)).to be(true)
  end

  it 'que una persona atendiera en una campaña pasada no calla a la de hoy' do
    old = tracking
    old.update_columns(handoff_attended_at: 1.day.ago, created_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
    expect(TrackingCampaigns::HandoffAttention.seller_owns?(conversation)).to be(true)
    expect(TrackingCampaigns::HandoffAttention.seller_owns?(conversation, since: Time.current)).to be(false)
  end
end
