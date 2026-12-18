# frozen_string_literal: true

require 'rails_helper'

# 2026-12-15: las reglas de envío (descanso, horario, tope, calentar) se deciden por bandeja y cada campaña nueva nace con
# ellas; Comunicar, Invitar y Recordar quedan fuera del descanso. Las campañas que ya existían no cambian.
RSpec.describe TrackingCampaigns::SendRules, type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:email_inbox) { create(:channel_email, account: account).inbox }
  let(:wa_inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }

  it 'de fábrica: 7 días solo del mismo canal, fuera Comunicar, Invitar y Recordar, en horario hábil y sin tope' do
    expect(described_class.for(wa_inbox)).to include('rest_days' => 7, 'rest_all_channels' => false, 'working_hours' => true,
                                                     'daily_cap' => nil, 'rest_exempt' => %w[communicate invite renew])
    expect(described_class.campaign_values(wa_inbox, 'communicate')['rest_days']).to eq(0)
    expect(described_class.campaign_values(wa_inbox, 'offer')['rest_days']).to eq(7)
  end

  it 'se guarda en la bandeja sin borrar el escalamiento; calentar solo en correo' do
    email_inbox.update!(auto_assignment_config: { 'escalation' => { 'enabled' => true } })
    described_class.save(email_inbox, { rest_days: '3', daily_cap: '100', warmup: true, rest_exempt: %w[communicate x] })
    expect(described_class.for(email_inbox.reload)).to include('rest_days' => 3, 'daily_cap' => 100, 'warmup' => true,
                                                               'rest_exempt' => %w[communicate])
    expect(email_inbox.auto_assignment_config.dig('escalation', 'enabled')).to be(true)
    expect(described_class.save(wa_inbox, { warmup: true })['warmup']).to be(false)
  end

  it 'una campaña nueva que no trae valores (Dali, el Constructor) nace con los de su bandeja; la pantalla manda los suyos' do
    described_class.save(wa_inbox, { rest_days: 5, working_hours: false, daily_cap: 250 })
    made = TrackingCampaigns::Motor2Form.new(account, admin, { name: 'Dali', inbox_id: wa_inbox.id, brief: { kind: 'offer' } }).save[:campaign]
    expect(made.brief['rest_days']).to eq(5)
    expect(made).to have_attributes(respect_working_hours: false, daily_cap: 250)

    told = TrackingCampaigns::Motor2Form.new(account, admin, { name: 'Pantalla', inbox_id: wa_inbox.id, respect_working_hours: true,
                                                               daily_cap: nil, brief: { kind: 'offer', rest_days: 0 } }).save[:campaign]
    expect(told.brief['rest_days']).to eq(0)
    expect(told).to have_attributes(respect_working_hours: true, daily_cap: nil)

    notice = TrackingCampaigns::Motor2Form.new(account, admin,
                                               { name: 'Aviso', inbox_id: wa_inbox.id, brief: { kind: 'communicate' } }).save[:campaign]
    expect(notice.brief['rest_days']).to eq(0)
    expect(notice.brief['offer_what']).to eq('Aviso') # Comunicar ya no pide «Qué comunicas»: {{oferta}} es el nombre
  end

  it 'la revisión dice qué reglas trae' do
    campaign = account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'saved', inbox: wa_inbox, user: admin,
                                                  brief: { 'kind' => 'offer', 'rest_days' => 7 }, respect_working_hours: true)
    item = TrackingCampaigns::Motor2Check.new(campaign).call.find { |i| i[:key] == :send_rules }
    expect(item[:text]).to include('descanso de 7 días (solo este canal)', 'en horario hábil', 'sin tope por día')
  end

  it 'la pestaña de la bandeja: todos la ven, solo el Administrador la cambia' do
    url = "/api/v1/accounts/#{account.id}/inboxes/#{wa_inbox.id}/campaign_rules"
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('applies' => true, 'email' => false)
    patch url, params: { rest_days: 2 }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
    patch url, params: { rest_days: 2, rest_exempt: %w[invite] }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['rules']).to include('rest_days' => 2, 'rest_exempt' => %w[invite])
  end
end
