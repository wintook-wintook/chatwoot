# frozen_string_literal: true

require 'rails_helper'

# Generar citas (appointments, 2026-12-15): Ofrecer sin Catálogo. Presenta lo que hace la empresa y su gancho para que agende;
# la cita es lo de inicio, usa el tipo de cita de Agenda avanzada, no cotiza ni recomienda productos y la vigencia del gancho
# termina la campaña.
RSpec.describe 'Campaña «Generar citas»' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:host) { create(:user, account: account) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Diagnóstico', minutes: 40, modality: 'in_person', location: 'A domicilio',
                            public_token: SecureRandom.hex(8))
  end
  let(:brief) do
    TrackingCampaigns::Motor2Brief.brief('kind' => 'appointments', 'offer_what' => 'Mantenimiento de aire acondicionado',
                                         'valid_until' => 10.days.from_now.to_date.iso8601,
                                         'facts' => { 'hook' => 'Diagnóstico gratis', 'services' => 'Instalación y reparación',
                                                      'why' => 'Garantía por escrito' })
  end
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Citas', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       brief: brief)
  end

  def config_for(settings = {})
    attend = TrackingCampaigns::CampaignAgent.starter(account).deep_merge('settings' => settings)
    template = TrackingCampaigns::CampaignAgent.new(campaign, admin).save!(attend)
    Motor2::Config.new(template.reload, campaign: campaign)
  end

  it 'guarda el gancho y la vigencia, sin productos, y la cita es lo de inicio' do
    expect(brief).to include('kind' => 'appointments', 'offer_goal' => 'appointment')
    expect(brief['facts']).to include('hook' => 'Diagnóstico gratis', 'services' => 'Instalación y reparación')
    expect(brief['valid_until']).to be_present
    expect(brief).not_to have_key('products')
    expect(TrackingCampaigns::CampaignKit.goals('appointments')).to eq(%w[appointment relay])
  end

  it 'la IA sabe para qué es y el gancho, y no cotiza ni recomienda productos' do
    config = config_for('quote' => { 'mode' => 'draft' }, 'price_source' => 'catalog')
    prompt = config.function.prompt
    expect(prompt).to include('GENERAR CITAS', 'El gancho para la cita (p. ej. diagnóstico gratis): Diagnóstico gratis',
                              'Por qué elegirnos: Garantía por escrito')
    expect(config.function.skills).to include('quote' => { 'on' => false }, 'recommend' => { 'on' => false })
  end

  it 'agenda con el tipo de cita de Agenda avanzada' do
    allow_any_instance_of(AppointmentType).to receive(:host_ids).and_return([host.id]) # rubocop:disable RSpec/AnyInstance
    config = config_for('appointment_type_id' => type.id.to_s, 'appointment_offer' => 'slots')
    expect(config.function.appointment?).to be(true)
    expect(config.skill('appointments')).to include('label' => 'Diagnóstico', 'user_ids' => [host.id])
  end

  it 'termina sola cuando vence el gancho y lleva «Último aviso» y recordatorio de la cita' do
    form = TrackingCampaigns::Motor2Form.allocate
    expect(form.send(:offer_end, brief)).to eq(TrackingCampaigns::OfferProducts.ends_at(brief['valid_until']))
    expect(TrackingCampaigns::LastCall::KINDS).to include('appointments')
    expect(TrackingCampaigns::AppointmentReminder::KINDS).to include('appointments')
    expect(TrackingCampaigns::CampaignKit.sanitize('appointments', 'last_call' => { 'on' => true })['last_call']).to be_present
  end
end
