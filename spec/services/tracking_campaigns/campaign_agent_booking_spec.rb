# frozen_string_literal: true

require 'rails_helper'

# Ofrecer › «Agendarle una cita» con un tipo de cita de Agenda avanzada (2026-12-15): quién atiende, duración y modalidad
# salen del tipo; no hace falta marcar calendarios. Solo en Ofrecer.
RSpec.describe TrackingCampaigns::CampaignAgent do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:host) { create(:user, account: account) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Prueba de manejo', minutes: 45, modality: 'in_person', location: 'Sucursal Centro',
                            public_token: SecureRandom.hex(8))
  end

  def campaign(kind)
    account.tracking_campaigns.create!(name: 'Prueba', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       brief: { 'kind' => kind, 'offer_goal' => 'appointment', 'offer_what' => 'Autos' })
  end

  def attend(extra = {})
    described_class.starter(account).deep_merge('settings' => { 'appointment_type_id' => type.id.to_s, 'appointment_offer' => 'slots' }
                                                                .merge(extra))
  end

  def config_for(camp)
    template = described_class.new(camp, admin).save!(attend)
    Motor2::Config.new(template.reload, campaign: camp)
  end

  it 'con tipo de cita agenda aunque no marque calendarios, con lo del tipo' do
    allow_any_instance_of(AppointmentType).to receive(:host_ids).and_return([host.id]) # rubocop:disable RSpec/AnyInstance
    camp = campaign('offer')
    config = config_for(camp)
    expect(config.function.appointment?).to be(true)
    expect(config.skill('appointments')).to include('minutes' => 45, 'label' => 'Prueba de manejo', 'location' => 'Sucursal Centro',
                                                    'user_ids' => [host.id], 'appointment_type_id' => type.id)
    expect(described_class.attend(camp.reload.tracking_template)['settings']).to include('appointment_type_id' => type.id)
    expect(TrackingCampaigns::Motor2Check.new(camp.reload).call.find { |i| i[:key] == :appointment })
      .to include(level: 'ok', text: 'Agenda citas de «Prueba de manejo».')
  end

  it 'en Reactivar no se usa, aunque venga de otra campaña' do
    config = config_for(campaign('reactivate'))
    expect(config.data['booking'].to_h['appointment_type_id']).to be_nil
    expect(config.function.appointment?).to be(false)
  end

  it 'sin tipo, como antes: con los calendarios marcados' do
    camp = campaign('offer')
    template = described_class.new(camp, admin).save!(attend('appointment_type_id' => '', 'appointment_user_ids' => [host.id]))
    config = Motor2::Config.new(template.reload, campaign: camp)
    expect(config.function.appointment?).to be(true)
    expect(config.skill('appointments')).to include('user_ids' => [host.id], 'kind' => 'llamada')
  end

  it 'con «cita» pero sin calendario ni tipo de cita, lo trata como «pasarlo» (antes se quedaba callado)' do
    camp = campaign('offer')
    template = described_class.new(camp, admin).save!(attend('appointment_type_id' => '', 'appointment_user_ids' => []))
    function = Motor2::Config.new(template.reload, campaign: camp).function
    expect(function.appointment?).to be(false)
    expect(function.goal).to eq('relay')
  end

  it 'con cita y sin nadie a quién pasar, la revisión avisa (no impide lanzar) y habla de quien pide una persona' do
    camp = campaign('offer')
    described_class.new(camp, admin).save!(attend)
    relay = TrackingCampaigns::Motor2Check.new(camp.reload).call.find { |i| i[:key] == :relay }
    expect(relay).to include(level: 'warning')
    expect(relay[:text]).to include('si alguien pide hablar con una persona')
  end

  # 2026-12-18: con cita y la persona elegida en «Cómo platica», ya no avisa que «la bandeja no tiene agente».
  it 'con cita y la persona elegida, la revisión queda en verde con su nombre' do
    camp = campaign('offer')
    camp.update!(brief: camp.brief.merge('relay' => 'agent', 'relay_user_id' => host.id))
    described_class.new(camp, admin).save!(attend)
    relay = TrackingCampaigns::Motor2Check.new(camp.reload).call.find { |i| i[:key] == :relay }
    expect(relay).to include(level: 'ok', text: "Si pide hablar con una persona, lo pasa a «#{host.name}».")
  end
end
