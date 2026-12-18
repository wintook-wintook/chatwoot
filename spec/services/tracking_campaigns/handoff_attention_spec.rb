# frozen_string_literal: true

require 'rails_helper'

# prospeccion P2b (docs/prospeccion_estudio.md §10.9) — el vendedor entró: la IA se calla.
RSpec.describe TrackingCampaigns::HandoffAttention do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:inbox) { create(:inbox, account: account) }
  let(:board) { create(:kanban_type_process, account: account) }
  let(:hot) { create(:kanban_process, kanban_type_process: board) }
  let(:won) { create(:kanban_process, kanban_type_process: board) }
  let(:campaign) do
    create(:tracking_campaign, account: account, inbox: inbox, purpose: 'prospecting', daily_cap: 30,
                               handoff_board: board, handoff_column: hot)
  end
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: seller) }
  let!(:tracking) do
    create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation: conversation,
                              tracking_campaign: campaign, status: 'active', prospect_stage: 'handed_off',
                              handed_off_at: 1.hour.ago, handoff_due_at: 3.hours.from_now)
  end

  def reply(attributes = {})
    create(:message, { account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                       sender: seller, content: 'Hola, soy Ana' }.merge(attributes))
  end

  it 'el vendedor escribió: atendido, el seguimiento cumple su objetivo y queda nota' do
    reply

    expect(described_class.check(tracking)).to be(true)
    expect(tracking.reload).to have_attributes(status: 'objective_met')
    expect(tracking.handoff_attended_at).to be_present
    expect(described_class.seller_owns?(conversation)).to be(true)
    expect(conversation.messages.activity.last.content).to start_with('🤝 Ana')
  end

  # 2026-12-17 (dev.wintook.com): el correo de OTRA campaña a la misma conversación salía con el nombre de la vendedora
  # y contaba como «atendió al interesado»: la IA dejaba de contestar.
  it 'lo que manda la IA o el toque de otra campaña no cuenta como que lo atendió una persona' do
    reply(content_attributes: { ai_agent: true, ai_agent_name: 'Ana', campaign_touch: true })
    reply(content_attributes: { ai_agent: true })

    expect(described_class.check(tracking)).to be(false)
    expect(described_class.seller_owns?(conversation)).to be(false)
  end

  it 'el toque de otro seguimiento en la misma conversación tampoco' do
    tracking.update_columns(status: 'cancelled') # rubocop:disable Rails/SkipsModelValidations -- su campaña ya terminó
    other = create(:contact_tracking, account: account, inbox: inbox, contact: conversation.contact, conversation: conversation,
                                      status: 'scheduled')
    TrackingDelivery.create!(account_id: account.id, contact_tracking_id: other.id, message_id: reply.id, attempt_number: 1,
                             kind: TrackingDelivery::KINDS.first)

    expect(described_class.check(tracking)).to be(false)
  end

  it 'la nota sale en el idioma de la cuenta' do
    account.update!(locale: 'es')
    reply
    I18n.with_locale(:en) { described_class.check(tracking) }

    expect(conversation.messages.activity.last.content).to include('atendió al interesado')
  end

  it 'sin nadie del equipo todavía: sigue pendiente y la IA sigue' do
    reply(content_attributes: { sentiment_auto_reply: true })

    expect(described_class.check(tracking)).to be(false)
    expect(tracking.reload.status).to eq('active')
    expect(described_class.seller_owns?(conversation)).to be(false)
  end

  describe 'se revisa al momento' do
    it 'un mensaje del vendedor encola la revisión unos segundos después' do
      expect { reply }.to have_enqueued_job(TrackingCampaigns::HandoffAttendedJob).with(conversation.id)
    end

    it 'una nota privada no la encola' do
      expect { reply(private: true) }.not_to have_enqueued_job(TrackingCampaigns::HandoffAttendedJob)
    end

    it 'mover la tarjeta a mano la encola y la marca atendida' do
      perform_enqueued_jobs(only: TrackingCampaigns::HandoffAttendedJob) do
        Kanban::FunnelMover.new(conversation).move!(board, won, source: 'manual', reason: 'avanzó', user_id: seller.id)
      end

      expect(tracking.reload.handoff_attended_at).to be_present
    end

    it 'sin interesado entregado en la conversación no encola nada' do
      tracking.update_columns(handoff_attended_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

      expect { reply }.not_to have_enqueued_job(TrackingCampaigns::HandoffAttendedJob)
    end
  end

  it 'ya atendido: el analizador no contesta ni escala a BotSeller' do
    tracking.update_columns(handoff_attended_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    incoming = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                                sender: conversation.contact, content: '¿Y el precio?')
    job = ContactTrackingResponseAnalyzerJob.new
    allow(job).to receive(:process_message_for_tracking)

    job.perform(incoming.id)

    expect(job).not_to have_received(:process_message_for_tracking)
  end
end
