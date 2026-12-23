require 'rails_helper'

# docs/mejoras_agente_soporte_plan.md F7: la revisión en vivo de los canales que no son WhatsApp Cloud.
RSpec.describe Support::Checks::ChannelLive do
  let(:account) { create(:account) }
  let(:api) { "https://api.telegram.org/bot#{telegram.bot_token}/getWebhookInfo" }
  let(:telegram) do
    stub_request(:any, %r{api.telegram.org/bot}).to_return(status: 200, body: { ok: true, result: { username: 'bot' } }.to_json,
                                                           headers: { 'Content-Type' => 'application/json' })
    create(:channel_telegram, account: account)
  end

  def live(channel) = described_class.new(channel.inbox, reconnect: 'Reconecta', where: 'Aquí').findings

  def telegram_says(status: 200, **result)
    telegram
    stub_request(:get, api).to_return(status: status, body: { ok: status == 200, result: result }.to_json,
                                      headers: { 'Content-Type' => 'application/json' })
    live(telegram).first
  end

  it 'Telegram: conectado, en otro sistema, sin webhook, con el token cambiado o con entregas fallidas' do
    with_modified_env FRONTEND_URL: 'https://app.test' do
      ours = "https://app.test/webhooks/telegram/#{telegram.bot_token}"
      expect(telegram_says(url: ours)).to have_attributes(code: 'channel.telegram.webhook', status: 'ok')
      expect(telegram_says(url: 'https://otro.com/x')).to have_attributes(status: 'fail', title: include('otro sistema'), action: 'Reconecta')
      expect(telegram_says(url: '')).to have_attributes(status: 'fail', title: include('no tiene a dónde'))
      expect(telegram_says(status: 401)).to have_attributes(code: 'channel.telegram.token_rejected', status: 'fail')
      failing = telegram_says(url: ours, pending_update_count: 3, last_error_date: 5.minutes.ago.to_i, last_error_message: '502')
      expect(failing).to have_attributes(status: 'fail', title: include('3 mensajes'), detail: include('502'))
    end
  end

  it 'si el proveedor no contesta, no truena y no enseña el token' do
    telegram
    stub_request(:get, api).to_timeout
    finding = live(telegram).first
    expect(finding.status).to eq('unknown')
    expect(finding.to_h.to_s).not_to include(telegram.bot_token)
  end

  it 'un canal sin revisión en vivo no trae nada' do
    expect(live(create(:channel_api, account: account))).to eq([])
  end
end
