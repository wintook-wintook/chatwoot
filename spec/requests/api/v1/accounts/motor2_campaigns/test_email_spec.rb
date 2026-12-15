# frozen_string_literal: true

require 'rails_helper'

# «Enviar prueba a:» — el correo del toque a quien se escriba (por omisión, quien la arma), con los adjuntos que
# llevaría el primer correo de la campaña.
RSpec.describe 'Motor2 campaigns › Enviar prueba' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:seller) { Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true, settings: {} }, user: admin).save }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'saved', tracking_template: seller, user: admin, inbox: inbox,
                                       brief: { 'kind' => 'offer', 'offer_what' => 'Promo' }, touches: { 'attempts' => 2 })
  end
  let(:url) { "/api/v1/accounts/#{account.id}/motor2_campaigns/test_email" }

  before { ActiveJob::Base.queue_adapter = :test }

  it 'por omisión va al correo de quien la arma' do
    post url, params: { subject: 'Hola', body: 'Texto' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['sent_to']).to eq(admin.email)
  end

  it 'va al correo que se escribe y rechaza uno mal escrito' do
    post url, params: { to: 'otra@empresa.com', subject: 'Hola', body: 'Texto' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['sent_to']).to eq('otra@empresa.com')

    post url, params: { to: 'no-es-correo', subject: 'Hola', body: 'Texto' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('no es un correo válido')
  end

  it 'lleva los archivos del primer correo («Desde el primer envío»)' do
    AiAgentAttachment.create!(account: account, tracking_campaign: campaign, name: 'flyer', rules: { 'first' => true },
                              file: fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png'))
    ids = nil
    allow(Motor2CampaignMailer).to receive(:test_touch).and_wrap_original do |original, **args|
      ids = args.dig(:files, :ids)
      original.call(**args)
    end
    post url, params: { subject: 'Hola', body: 'Texto', campaign_id: campaign.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(ids.size).to eq(1)

    mail = Motor2CampaignMailer.test_touch(to: 'a@b.com', subject: 'Hola', body: 'Texto', files: { ids: ids })
    expect(mail.attachments.map(&:filename)).to eq(['sample.png'])
  end

  it 'el bloque «Botón» llega como botón, igual que en el toque real' do
    body = "Regístrate aquí: [Registro](https://x.com/r)\n\n[REGISTRATE AQUÍ](https://x.com/r)"
    html = Motor2CampaignMailer.test_touch(to: 'a@b.com', subject: 'Hola', body: body).body.decoded
    expect(html).to include('bgcolor="#369eff"').and include('>REGISTRATE AQUÍ</a>')
    expect(html).to include('Regístrate aquí: <a href="https://x.com/r">Registro</a>')
  end
end
