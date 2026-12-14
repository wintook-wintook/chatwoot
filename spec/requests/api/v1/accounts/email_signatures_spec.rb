# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Firmas de correo' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/email_signatures" }
  let(:headers) { admin.create_new_auth_token }

  it 'crear con su imagen, vista previa sin guardar, duplicar y editar' do
    post url, params: { name: 'Ventas', layout: 'left', color: '#112233', data: { person: 'Ana' }.to_json,
                        image: fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png') }, headers: headers
    expect(response).to have_http_status(:created)
    id = response.parsed_body['id']
    expect(response.parsed_body).to include('principal' => true, 'image_url' => be_present)

    post "#{url}/preview", params: { id: id, layout: 'text', data: { person: 'Beto' }.to_json }, headers: headers, as: :json
    expect(response.parsed_body['html']).to include('Beto')
    expect(EmailSignature.find(id).data['person']).to eq('Ana')

    post "#{url}/#{id}/duplicate", headers: headers
    expect(response.parsed_body).to include('name' => 'Ventas (copia)', 'principal' => false, 'image_url' => be_present)

    patch "#{url}/#{id}", params: { name: 'Ventas (copia)' }, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'una en uso no se borra sin decir qué queda' do
    signature = account.email_signatures.create!(name: 'Ventas')
    campaign = account.tracking_campaigns.create!(name: 'Navidad', engine: '2', status: 'saved', user: admin, scheduled_for: Time.current,
                                                  brief: { 'kind' => 'communicate', 'signature_id' => signature.id })
    delete "#{url}/#{signature.id}", headers: headers
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body['campaigns']).to eq(['Navidad'])

    delete "#{url}/#{signature.id}?replacement=none", headers: headers
    expect(response).to have_http_status(:no_content)
    expect(campaign.reload.brief['signature_id']).to eq('none')
  end
end
