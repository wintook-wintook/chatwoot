# frozen_string_literal: true

require 'rails_helper'

# «Reemplazar archivo»: otro archivo en el mismo lugar; su descripción y su regla se quedan.
RSpec.describe 'Reemplazar archivo' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:seller) do
    Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: false, settings: {} }, user: admin).save
  end
  let(:png) { fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png') }
  let(:pdf) { fixture_file_upload(Rails.root.join('spec/assets/sample.pdf'), 'application/pdf') }

  it 'en el agente: mismo nombre, otro archivo, la regla sigue' do
    file = AiAgentAttachment.create!(account: account, tracking_template: seller, name: 'catalogo', file: png)
    seller.update!(resources: { 'files' => { 'catalogo' => { 'about' => 'El catálogo', 'ask' => true } } })
    patch "/api/v1/accounts/#{account.id}/tracking_templates/#{seller.id}/attachments/#{file.id}",
          params: { file: pdf }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('name' => 'catalogo', 'content_type' => 'application/pdf')
    expect(seller.reload.file_rules['catalogo']).to include('about' => 'El catálogo')
  end

  it 'en la campaña: su descripción y cuándo va se quedan' do
    campaign = account.tracking_campaigns.create!(name: 'Promo', engine: '2', status: 'saved', inbox: inbox, user: admin,
                                                  scheduled_for: 1.day.from_now, brief: { 'kind' => 'offer' }, touches: { 'attempts' => 2 })
    file = AiAgentAttachment.create!(account: account, tracking_campaign: campaign, name: 'promo', file: png,
                                     rules: { 'about' => 'La promo', 'interest' => true })
    patch "/api/v1/accounts/#{account.id}/motor2_campaigns/#{campaign.id}/files/#{file.id}",
          params: { file: pdf }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('name' => 'promo', 'content_type' => 'application/pdf')
    expect(file.reload.rules).to include('about' => 'La promo', 'interest' => true)
  end
end
