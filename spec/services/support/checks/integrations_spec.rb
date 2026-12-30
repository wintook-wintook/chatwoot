require 'rails_helper'

# I0 e I1 (docs/dali_terceros_y_correo_plan.md §8 bis): si cada integración funciona y desde cuándo falla.
RSpec.describe Support::Checks::Integrations do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "https://otro-sistema.com/aviso?token=secreto-#{SecureRandom.hex(4)}" }

  def call(user = admin, **args)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**args).findings
  end

  def by(code) = call.find { |item| item.code == "integration.#{code}" }

  it 'el webhook: sin registro, funcionó, falla y desde cuándo; nunca la dirección completa' do
    create(:webhook, account: account, url: url)
    expect(by('webhook.unknown')).to be_present

    stub_request(:post, url).to_return(status: 200)
    WebhookJob.perform_now(url, { event: 'x' })
    expect(by('webhook.ok').title).to include('otro-sistema.com')

    travel 1.minute
    stub_request(:post, url).to_return(status: 404)
    WebhookJob.perform_now(url, { event: 'x' })
    found = by('webhook.failing')
    expect(found).to have_attributes(status: 'fail', title: include('esa dirección ya no existe'), detail: include('Funcionó por última vez'))
    expect(call.to_json).not_to include('secreto')
  end

  it 'la que no deja rastro: no dice que funciona; la desconectada sí se nota' do
    create(:integrations_hook, account: account, app_id: 'slack', status: 'disabled')
    create(:integrations_hook, :dyte, account: account) if FactoryBot.factories[:integrations_hook].defined_traits.map(&:name).include?('dyte')
    expect(by('disabled').status).to eq('fail')
  end

  it 'el sistema administrativo con el CRM' do
    CrmSetting.for_account(account).update!(erp_connection: { 'erp_type' => 'microsip', 'engine' => 'firebird', 'host' => 'x' })
    account.reload
    Support::ResourceStatus.error!('crm_erp', account.id, 'connection refused')
    expect(by('erp.failing').title).to include('no se pudo llegar al servidor')
  end

  it 'solo Administradores; sin ninguna lo dice' do
    expect(by('none')).to be_present
    expect { call(create(:user, account: account, role: :agent)) }.to raise_error(ArgumentError)
  end
end
