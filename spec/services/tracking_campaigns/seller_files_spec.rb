# frozen_string_literal: true

require 'rails_helper'

# Campaña nueva: trae los archivos y lo de «Cómo atiende» del «Vendedor de campaña» de Agentes listos.
RSpec.describe TrackingCampaigns::SellerFiles do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:settings) { { 'attend_hours' => 3, 'reply_wait' => 8, 'follow_up' => { 'nudges' => 1, 'templates' => [], 'template_days' => 2 } } }
  let(:seller) do
    Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor listo', display_name: 'Sofi', enabled: false,
                                           settings: settings }, user: admin).save
  end

  def upload = fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png')

  def campaign
    account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'saved', inbox: inbox, user: admin, scheduled_for: 1.day.from_now,
                                       brief: { 'kind' => 'offer', 'offer_what' => 'Promo' }, touches: { 'attempts' => 2 })
  end

  before do
    AiAgentAttachment.create!(account: account, tracking_template: seller, name: 'catalogo', file: upload)
    seller.update!(resources: { 'files' => { 'catalogo' => { 'about' => 'El catálogo', 'first' => true, 'interest' => false,
                                                             'ask' => true, 'attempts' => [2] } } })
  end

  it 'copia los archivos del vendedor listo con su regla, sin repetirlos' do
    camp = campaign
    expect(described_class.copy!(camp)).to eq(1)
    file = camp.files.sole
    expect(file.name).to eq('catalogo')
    expect(file.rules).to include('about' => 'El catálogo', 'first' => true, 'ask' => true, 'interest' => false)
    expect(file.file.blob).to eq(seller.ai_agent_attachments.sole.file.blob)
    expect(described_class.copy!(camp)).to eq(0)
    expect(camp.files.count).to eq(1)
  end

  it 'no copia nada sin vendedor listo (los que arma cada campaña no cuentan)' do
    seller.update_columns(campaign_owned: true) # rubocop:disable Rails/SkipsModelValidations
    expect(described_class.copy!(campaign)).to eq(0)
  end

  it 'al crearla por la API ya trae los archivos', type: :request do
    post "/api/v1/accounts/#{account.id}/motor2_campaigns",
         params: { name: 'Nueva', inbox_id: inbox.id, brief: { kind: 'offer', offer_what: 'Promo' }, touches: { attempts: 2 } },
         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(TrackingCampaign.find(response.parsed_body['id']).files.pluck(:name)).to eq(['catalogo'])
  end

  describe 'CampaignAgent' do
    it 'lo de inicio sale del vendedor listo, con cuánto espera antes de contestar' do
      seller
      defaults = TrackingCampaigns::CampaignAgent.defaults(account)
      expect(defaults['display_name']).to eq('Sofi')
      expect(defaults['settings']).to include('attend_hours' => 3, 'reply_wait' => 8)
    end

    it 'los toques del vendedor listo: los minutos se suben a horas' do
      seller.update!(retry_interval_value: 90, retry_interval_unit: 'minutes', follow_up_attempts: 3)
      expect(TrackingCampaigns::CampaignAgent.touch_defaults(account))
        .to include('attempts' => 3, 'every_value' => 2, 'every_unit' => 'hours', 'from' => 'agent')
    end

    it 'sin vendedor listo: los de la última campaña lanzada, menos Comunicar (no lleva recordatorios)' do
      seller.update!(archived_at: Time.current)
      build = lambda do |kind, attempts, status|
        account.tracking_campaigns.create!(name: "#{kind} #{status}", engine: '2', user: admin, brief: { 'kind' => kind }, status: status,
                                           touches: { 'attempts' => attempts, 'every_value' => 2, 'every_unit' => 'days' })
      end
      build.call('offer', 3, 'finished').update!(updated_at: 1.day.ago)
      build.call('offer', 1, 'saved')
      build.call('communicate', 1, 'finished')
      expect(TrackingCampaigns::CampaignAgent.touch_defaults(account)).to include('attempts' => 3, 'name' => 'offer finished')
    end

    it 'el agente de la campaña guarda reply_wait (Motor2.wait_for lo usa)' do
      camp = campaign
      template = TrackingCampaigns::CampaignAgent.new(camp, admin).save!(TrackingCampaigns::CampaignAgent.defaults(account))
      expect(template.motor2.dig('answers', 'reply_wait')).to eq(8)
    end
  end

  describe 'Motor2::AgentForm (guardar desde la página del agente)' do
    it 'no pierde first, interest, confirm ni about de las reglas de los archivos' do
      rules = { 'catalogo' => { 'about' => 'El catálogo', 'first' => true, 'interest' => true, 'confirm' => true, 'attempts' => ['2'] } }
      template = Motor2::AgentForm.new(account, { 'file_rules' => rules }, user: admin, template: seller).build
      expect(template.resources['files']['catalogo'])
        .to include('about' => 'El catálogo', 'first' => true, 'interest' => true, 'confirm' => true, 'attempts' => [2])
    end
  end
end
