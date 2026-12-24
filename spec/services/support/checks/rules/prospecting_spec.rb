require 'rails_helper'

# docs/soporte_eficiente_plan.md F5: «no salen los correos», «rebotan», «subí mi lista y no aparecen».
RSpec.describe Support::Checks::Rules::Prospecting do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account, email: 'ventas@miempresa.mx').inbox }
  let(:campaign) { create(:tracking_campaign, account: account, name: 'Talleres', inbox: inbox, engine: '2', scheduled_for: 1.day.ago) }
  let(:contact) { create(:contact, account: account, name: 'Rosa Díaz', email: 'rosa@taller.mx') }
  let(:dns) { { domain: 'miempresa.mx', free: false, spf: true, dmarc: true, dkim: nil } }

  before { allow(TrackingCampaigns::EmailDomainCheck).to receive(:call) { dns } }

  def check(user = admin, **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**)
  end

  def codes(**) = check(**).findings.map(&:code).grep(/prospecting/).map { |code| code.delete_prefix('rules.prospecting.') }

  def tracked(**attrs)
    create(:contact_tracking, account: account, inbox: inbox, contact: contact, tracking_campaign: campaign, scheduled_for: 1.day.from_now, **attrs)
  end

  it 'sana no dice nada; rebotes, espera, lista recortada y dominio sin DMARC sí' do
    campaign
    expect(codes(campaign: 'Talleres')).to eq([])

    tracked(status: 'cancelled').update_columns(prospect_exit: 'bounced', attempt_count: 1, last_attempt_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    held = tracked(status: 'scheduled')
    TrackingCampaigns::SendWaits.mark!(held, 'daily_cap', held.reload.scheduled_for)
    ProspectList.create!(account: account, tracking_campaign: campaign, name: 'Expo',
                         stats: { 'rows' => 10, 'valid' => 7, 'discarded' => { 'role' => 3 } })
    dns[:dmarc] = false

    report = check(campaign: 'Talleres')
    expect(codes(campaign: 'Talleres')).to eq(%w[bounced waiting list domain])
    texts = report.findings.map { |item| [item.title, item.detail].join(' ') }.join("\n")
    expect(texts).to include('Rebotaron 1 de 1 correos (100%)', 'por el tope de envíos del día', '3 de rol (info@, ventas@…)', 'le falta DMARC')
  end

  it 'la revisión de campañas por correo ya lo incluye' do
    dns.merge!(free: true, domain: 'gmail.com')
    report = Support::Checks::Campaigns.new(account: account, user: admin, grant: Access::Grant.for(nil)).call(campaign_id: campaign.id)
    expect(report.problem_codes).to include('rules.prospecting.free_domain')
  end

  it 'una persona: rebotó, se dio de baja, en cuarentena, le toca después o está excluida' do
    contact
    expect(codes(customer: 'rosa@taller.mx')).to eq(['person.never'])
    contact.update_columns(email_bounced_at: 1.day.ago, opted_out_at: 1.day.ago, list_quarantine: true) # rubocop:disable Rails/SkipsModelValidations
    tracked(status: 'scheduled')
    expect(codes(customer: 'Rosa')).to eq(%w[person.opted_out person.bounced person.quarantine person.waiting])

    EmailSuppression.add!(account, 'viejo@taller.mx', 'bounced')
    expect(codes(customer: 'viejo@taller.mx')).to eq(['person.suppressed'])
  end

  it 'sin acceso a Campañas no; un contacto de otra empresa no se encuentra' do
    create(:contact, account: create(:account), email: 'ajeno@otra.mx')
    expect { check(customer: 'ajeno@otra.mx') }.to raise_error(ArgumentError, /No encontré/)
    grant = instance_double(Access::Grant, allowed?: false)
    expect { described_class.new(account: account, user: admin, grant: grant).call }.to raise_error(ArgumentError, /No tienes acceso/)
  end
end
