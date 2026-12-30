require 'rails_helper'

# T1–T3 (docs/dali_terceros_y_correo_plan.md §4): ¿es el proveedor, es nuestro o es la cuenta?
RSpec.describe Support::ProviderOutage do
  before do
    allow(described_class).to receive(:queues_ok?).and_return(true)
    allow(Support::StatusPage).to receive(:trouble?).and_return(nil)
    Rails.cache.clear
  end

  def fail_in(count, factory, error, **channel)
    Array.new(count) do |index|
      account = create(:account)
      inbox = create(factory, account: account, **channel.transform_values { |value| value.respond_to?(:call) ? value.call(index) : value }).inbox
      create(:message, account: account, inbox: inbox, conversation: create(:conversation, account: account, inbox: inbox), message_type: :outgoing,
                       status: :failed, external_error: error)
      account
    end
  end

  def whatsapp(count,
               error = '131016: Service unavailable')
    fail_in(count, :channel_whatsapp, error, sync_templates: false,
                                             validate_provider_config: false)
  end

  it 'tres empresas con la misma falla del servicio: es el proveedor, sin decir cuántas ni cuáles' do
    accounts = whatsapp(3)
    allow(Support::StatusPage).to receive(:trouble?).with('whatsapp').and_return(true)
    found = described_class.finding('whatsapp')
    expect(found).to have_attributes(code: 'system.provider.down', title: include('no es tu configuración'), detail: include('página de estado'))
    expect(found.to_h.to_json).not_to match(/#{accounts.map { |item| Regexp.escape(item.name) }.join('|')}|empresa/)
  end

  it 'dos: no lo asegura. Rechazos de la cuenta (pago, 24 horas): no son del proveedor' do
    whatsapp(2)
    expect(described_class.finding('whatsapp')).to have_attributes(code: 'system.provider.unsure', status: 'unknown')
    Message.delete_all
    Rails.cache.clear
    whatsapp(3, '131042: Business eligibility payment issue')
    expect(described_class.finding('whatsapp')).to be_nil
  end

  it 'varios de dueños distintos a la vez: es nuestro. Con las colas atrasadas no culpa a nadie' do
    whatsapp(3)
    fail_in(3, :channel_telegram, 'execution expired', bot_token: ->(index) { "tok#{index}" })
    expect(described_class.finding('whatsapp').code).to eq('system.provider.many')
    allow(described_class).to receive(:queues_ok?).and_return(false)
    expect(described_class.finding('whatsapp')).to be_nil
  end

  it 'la falla vieja no cuenta' do
    whatsapp(3).each { |account| account.messages.update_all(created_at: 2.hours.ago) } # rubocop:disable Rails/SkipsModelValidations
    expect(described_class.finding('whatsapp')).to be_nil
  end

  it 'Dali lo dice en la revisión de mensajes' do
    account = whatsapp(3).first
    admin = create(:user, account: account, role: :administrator)
    report = Support::Checks::Messages.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))).call
    expect(report.findings.first.code).to eq('system.provider.down')
  end
end
