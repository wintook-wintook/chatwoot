require 'rails_helper'

# docs/agente_soporte_plan.md F6 (capa ① campañas): «no salen mis campañas».
RSpec.describe Support::Checks::Campaigns do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:channel) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false) }
  let(:template) { create(:tracking_template, account: account, whatsapp_templates: %w[sample_shipping_confirmation promo_vieja]) }
  let(:campaign) do
    create(:tracking_campaign, account: account, name: 'Buen Fin', inbox: channel.inbox, tracking_template: template,
                               scheduled_for: 2.days.ago, status: 'running')
  end

  def check(user = admin,
            **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user)),
                        zone: zone).call(**)
  end

  def finding(report, code) = report.findings.find { |item| item.code == code }

  it 'pausada sola por un error de Meta: cuál, desde cuándo y qué hacer' do
    campaign.update!(status: 'paused', paused_at: 1.hour.ago, paused_reason: 'Meta 132001: Template name does not exist')

    paused = finding(check(campaign_id: campaign.id), 'campaign.paused_by_error')
    expect(paused).to have_attributes(status: 'fail', detail: include('132001'), where: 'Agentes IA › Campañas › «Buen Fin»')
    expect(paused.title).to start_with('Se pausó sola desde el')
  end

  it 'guardada sin lanzar, ventana cerrada y pausada a mano' do
    campaign.update!(status: 'saved')
    expect(finding(check(name: 'buen'), 'campaign.saved').status).to eq('fail')

    campaign.update!(status: 'running', ends_at: 1.hour.ago)
    expect(finding(check(campaign_id: campaign.id), 'campaign.window_closed').status).to eq('warn')

    campaign.update!(status: 'paused', ends_at: nil)
    expect(finding(check(campaign_id: campaign.id), 'campaign.paused_by_hand').detail).to include('la IA tampoco contesta')
  end

  it 'la plantilla de un intento que ya no existe o no está aprobada' do
    titles = check(campaign_id: campaign.id).findings.select { |item| item.code == 'campaign.template_not_approved' }.map(&:title)
    expect(titles).to eq(['La plantilla «promo_vieja» ya no existe en Meta'])
  end

  it 'nadie inscrito, los omitidos con las palabras de la pantalla y los que esperan turno' do
    report = check(campaign_id: campaign.id)
    expect(finding(report, 'campaign.nobody_enrolled').status).to eq('fail')

    create(:tracking_campaign_entry, tracking_campaign: campaign, status: 'skipped', reason: 'not_contactable')
    create(:tracking_campaign_entry, tracking_campaign: campaign, status: 'skipped', reason: 'already_enrolled')
    enrolled = create(:tracking_campaign_entry, tracking_campaign: campaign)
    create(:contact_tracking, account: account, inbox: channel.inbox, contact: enrolled.contact, tracking_campaign: campaign,
                              status: 'scheduled', scheduled_for: 1.day.from_now)

    report = check(campaign_id: campaign.id)
    expect(finding(report, 'campaign.enrolled').title).to eq('Inscritos: 1')
    expect(finding(report, 'campaign.skipped.not_contactable')).to have_attributes(status: 'warn', title: 'Omitidos: sin teléfono o correo: 1')
    expect(finding(report, 'campaign.skipped.already_enrolled').status).to eq('ok')
    expect(finding(report, 'campaign.waiting').title).to start_with('1 esperan su turno, el siguiente sale el')
  end

  it 'va despacio porque el número llegó al límite diario de Meta' do
    create(:contact_tracking, account: account, inbox: channel.inbox, contact: create(:contact, account: account), tracking_campaign: campaign,
                              status: 'scheduled').update_columns(scheduled_for: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
    allow(TrackingDispatch).to receive(:enabled_for?).with(account.id).and_return(true)
    allow(TrackingDispatch::MessagingTier).to receive(:daily_limit).and_return(2_000)
    allow(TrackingDispatch::Claim).to receive(:day_remaining).and_return(0)
    expect(finding(check(campaign_id: campaign.id), 'campaign.meta_daily_limit')).to have_attributes(status: 'warn', detail: include('2000'))

    allow(TrackingDispatch::Claim).to receive(:day_remaining).and_return(5)
    expect(finding(check(campaign_id: campaign.id), 'campaign.meta_daily_limit')).to be_nil
  end

  it 'los envíos y por qué fallaron, traducidos' do
    stats = { delivered: 5, failed: 2, failure_reasons: [{ code: '131026', title: 'Message undeliverable', count: 2 }] }
    allow(TrackingCampaigns::DeliveryStats).to receive(:new).and_return(instance_double(TrackingCampaigns::DeliveryStats,
                                                                                        call: { campaign.id => stats }))

    report = check(campaign_id: campaign.id)
    expect(finding(report, 'campaign.deliveries')).to have_attributes(status: 'warn', detail: 'entregados: 5 · fallaron: 2')
    expect(finding(report, 'message.whatsapp.131026').detail).to include('2 contactos')
  end

  it 'con envíos y sin fallas (DeliveryStats real: lo que no hay vale 0)' do
    enrolled = create(:tracking_campaign_entry, tracking_campaign: campaign)
    tracking = create(:contact_tracking, account: account, inbox: channel.inbox, contact: enrolled.contact, tracking_campaign: campaign)
    TrackingDelivery.create!(account: account, contact_tracking: tracking, tracking_campaign: campaign, attempt_number: 1, kind: 'template',
                             status: 'delivered', sent_at: 1.hour.ago)

    expect(finding(check(campaign_id: campaign.id), 'campaign.deliveries')).to have_attributes(status: 'ok', detail: 'entregados: 1')
  end

  it 'de un vistazo, y sin permiso de Campañas no entra' do
    campaign.update!(status: 'saved')
    overview = check
    expect(overview.findings.first.title).to eq('«Buen Fin»')
    expect(overview.findings.map(&:code)).to include('campaign.saved') # la única que falla va a fondo
    expect(overview.findings.first.status).to eq('fail')

    create(:tracking_campaign, account: account, name: 'Otra', inbox: campaign.inbox, tracking_template: campaign.tracking_template, status: 'saved')
    expect(check.findings.map(&:code).uniq).to eq(['campaign.overview'])

    agent = create(:user, account: account, role: :agent)
    allow_any_instance_of(Access::Grant).to receive(:allowed?).with('campaigns').and_return(false) # rubocop:disable RSpec/AnyInstance
    expect { check(agent) }.to raise_error(ArgumentError, /Campañas/)
  end
end
