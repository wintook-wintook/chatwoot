require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F0: pestaña «Foro» del portal.
RSpec.describe 'Api::V1::Accounts::PortalForums', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:dali) do
    create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
  end
  let(:url) { "/api/v1/accounts/#{account.id}/portals/#{dali.slug}/forum" }
  let(:categories_body) do
    { category_list: { categories: [
      { id: 9, name: 'Soporte', slug: 'soporte', topic_count: 339, read_restricted: false,
        subcategory_list: [{ id: 21, name: 'Facturas', slug: 'facturas', topic_count: 4, read_restricted: true }] }
    ] } }.to_json
  end

  it 'regresa la configuración sin la llave y las categorías del portal en su idioma' do
    dali.update_forum!(url: 'https://foro.ejemplo.com', api_key: 'secreta')
    create(:category, portal: dali, account: account, locale: 'es', name: 'Soporte del portal', slug: 'soporte')
    get url, headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['forum']).to include('url' => 'https://foro.ejemplo.com', 'api_key_set' => true)
    expect(response.body).not_to include('secreta')
    expect(body['available']).to be(true)
    expect(body['portal_categories'].pluck('name')).to eq(['Soporte del portal'])
  end

  it 'guarda y avisa en palabras claras lo que falta' do
    patch url, headers: admin.create_new_auth_token, as: :json,
               params: { forum: { url: 'https://foro.ejemplo.com', author_id: admin.id, categories: [{ forum_id: 9, name: 'Soporte' }] } }
    expect(response).to have_http_status(:ok)
    expect(dali.reload.forum['categories'].size).to eq(1)

    patch url, headers: admin.create_new_auth_token, as: :json,
               params: { forum: { url: 'https://foro.ejemplo.com', categories: [{ forum_id: 9, name: 'Soporte' }] } }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('quién firma')
  end

  it '«Probar conexión» regresa las categorías del foro con las subcategorías y manda la llave guardada' do
    dali.update_forum!(url: 'https://foro.ejemplo.com', api_key: 'secreta', api_username: 'robot')
    stub = stub_request(:get, 'https://foro.ejemplo.com/categories.json?include_subcategories=true')
           .with(headers: { 'Api-Key' => 'secreta', 'Api-Username' => 'robot' })
           .to_return(status: 200, body: categories_body, headers: { 'Content-Type' => 'application/json' })

    post "#{url}/test", headers: admin.create_new_auth_token, as: :json
    expect(stub).to have_been_requested
    expect(response.parsed_body['categories']).to eq([
                                                       { 'id' => 9, 'name' => 'Soporte', 'slug' => 'soporte', 'topic_count' => 339,
                                                         'private' => false, 'parent_id' => nil, 'about_topic_id' => nil },
                                                       { 'id' => 21, 'name' => 'Facturas', 'slug' => 'facturas', 'topic_count' => 4,
                                                         'private' => true, 'parent_id' => 9, 'about_topic_id' => nil }
                                                     ])
  end

  it '«Probar conexión» explica el error del foro' do
    stub_request(:get, %r{https://otro.ejemplo.com/categories.json}).to_return(status: 403)
    post "#{url}/test", headers: admin.create_new_auth_token, params: { url: 'https://otro.ejemplo.com' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('el foro rechazó la llave o el usuario')
  end

  it 'solo los administradores' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  describe 'Traer ahora (F4)' do
    before { Redis::Alfred.delete(PortalForum::ImportJob.lock_key(dali.id)) }
    after { Redis::Alfred.delete(PortalForum::ImportJob.lock_key(dali.id)) }

    it 'encola la importación una sola vez y la pantalla sabe que está corriendo' do
      dali.update_forum!(url: 'https://foro.ejemplo.com', author_id: admin.id, categories: [{ forum_id: 9, name: 'Soporte' }])

      expect do
        post "#{url}/run", headers: admin.create_new_auth_token, as: :json, params: { force_topic_ids: [7] }
      end.to have_enqueued_job(PortalForum::ImportJob).with(dali.id, [7])
      expect(response).to have_http_status(:accepted)
      expect(response.parsed_body['running']).to be(true)

      post "#{url}/run", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['error']).to eq(I18n.t('portal_forum.already_running', locale: account.locale))
    end

    it 'pide guardar antes si no hay configuración, y es solo para administradores' do
      post "#{url}/run", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{url}/run", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
