# frozen_string_literal: true

require 'rails_helper'

# Campañas con cita (2026-12-15): después de agendar, ¿quién sigue la conversación? Antes se asignaba en silencio a quien
# atiende la cita y nadie lo decía. Ahora cuenta como pasarlo a una persona: asignada, esperando y con nota.
RSpec.describe TrackingCampaigns::AfterBooking do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:host) { create(:user, account: account, name: 'Mariana') }
  let(:ana) { create(:user, account: account, name: 'Ana López') }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: nil) }
  let(:meeting) { instance_double(CaseMeeting, organizer_id: host.id, organizer: host, starts_at: 1.day.from_now) }

  def outcomes_for(after_booking)
    brief = TrackingCampaigns::Motor2Brief.brief('kind' => 'appointments', 'offer_goal' => 'appointment', 'offer_what' => 'Diagnóstico',
                                                 'after_booking' => after_booking)
    camp = account.tracking_campaigns.create!(name: 'Citas', engine: '2', status: 'saved', user: admin, inbox: inbox,
                                              scheduled_for: Time.current, brief: brief)
    attend = TrackingCampaigns::CampaignAgent.starter(account).deep_merge('settings' => { 'appointment_user_ids' => [host.id] })
    template = TrackingCampaigns::CampaignAgent.new(camp, admin).save!(attend)
    tracking = create(:contact_tracking, account: account, contact: contact, inbox: inbox, conversation: conversation,
                                         tracking_template: template, tracking_campaign: camp, status: 'active')
    function = Motor2::Config.new(template.reload, campaign: camp).function
    [Motor2::Functions::CampaignSellerOutcomes.new(tracking, conversation, function), function, tracking]
  end

  it 'de inicio queda con quien atiende la cita, esperando a esa persona y con nota' do
    outcomes, function, tracking = outcomes_for(nil)
    outcomes.booked(meeting)
    expect(conversation.reload.assignee_id).to eq(host.id)
    expect(conversation.additional_attributes['handoff_at']).to be_present
    expect(tracking.reload.handed_off_at).to be_present
    expect(conversation.messages.where(private: true).last.content).to include('Sigue la conversación: Mariana')
    expect(function.offer_block).to include('la plática sigue con la persona que lo atiende en la cita')
  end

  it 'con «una persona», queda con ella y la IA dice su nombre' do
    outcomes, function, = outcomes_for('to' => 'person', 'user_id' => ana.id)
    expect(function.offer_block).to include('la plática sigue con Ana López')
    outcomes.booked(meeting)
    expect(conversation.reload.assignee_id).to eq(ana.id)
    expect(conversation.messages.where(private: true).last.content).to include('Sigue la conversación: Ana López')
  end

  it 'limpia lo que llega de la pantalla' do
    expect(described_class.sanitize('to' => 'otro')).to eq('to' => 'host')
    expect(described_class.sanitize('to' => 'person', 'team_id' => '7')).to eq('to' => 'person', 'team_id' => 7)
  end
end
