require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::PortalComments (moderación de la Comunidad)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:portal) do
    create(:portal, slug: 'portal-moderado', account: account,
                    config: { allowed_locales: %w[es], community: { comments: true } })
  end
  let(:article) { create(:article, portal: portal, account: account, author: admin, title: 'Cómo empezar') }
  let(:base_url) { "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/comments" }

  def comment!(status: 'pending', **attrs)
    article.portal_comments.create!({ portal: portal, body: 'Esto me ayudó', author_name: 'Laura Martínez',
                                      author_email: 'laura@example.com', status: status }.merge(attrs))
  end

  describe 'GET index' do
    it 'da los pendientes (los más viejos primero) y cuántos hay de cada estado' do
      older = comment!(created_at: 2.days.ago)
      newer = comment!
      comment!(status: 'approved')

      get base_url, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['payload'].pluck('id')).to eq([older.id, newer.id])
      expect(body['meta']['counts']).to eq('pending' => 2, 'approved' => 1, 'rejected' => 0, 'hidden' => 0)
      expect(body['payload'].first).to include('author_email' => 'laura@example.com', 'via' => 'email')
      expect(body['payload'].first['article']).to include('id' => article.id, 'title' => 'Cómo empezar')
    end

    it 'marca los que suenan a problema de la cuenta de quien escribe (foro → chat, F2)' do
      comment!(body: 'No me llegan los correos de mi bandeja')
      comment!(body: 'Cuales son mis cales de whatsapp')
      comment!
      get base_url, headers: admin.create_new_auth_token, as: :json
      marks = response.parsed_body['payload'].to_h { |comment| [comment['body'], comment['account_problem']] }
      expect(marks).to eq('No me llegan los correos de mi bandeja' => true, 'Cuales son mis cales de whatsapp' => true,
                          'Esto me ayudó' => false)
    end

    it 'filtra por estado' do
      approved = comment!(status: 'approved')
      comment!
      get base_url, params: { status: 'approved' }, headers: admin.create_new_auth_token
      expect(response.parsed_body['payload'].pluck('id')).to eq([approved.id])
    end

    it 'un agente que no es miembro del portal no puede moderar; un miembro sí' do
      get base_url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)

      portal.members << agent
      get base_url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'no deja ver los de un portal de otra cuenta' do
      other = create(:portal, slug: 'ajeno', account: create(:account))
      get "/api/v1/accounts/#{account.id}/portals/#{other.slug}/comments", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'PATCH update' do
    it 'aprueba, guarda quién lo hizo y regresa los pendientes que quedan' do
      comment = comment!
      comment!
      patch "#{base_url}/#{comment.id}", params: { status: 'approved' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(comment.reload).to have_attributes(status: 'approved', moderated_by_id: admin.id)
      expect(comment.moderated_at).to be_present
      expect(response.parsed_body['pending_count']).to eq(1)
    end

    it 'marcar «solución» lo publica; rechazarlo le quita la marca' do
      comment = comment!
      patch "#{base_url}/#{comment.id}", params: { solution: true }, headers: admin.create_new_auth_token, as: :json
      expect(comment.reload).to have_attributes(status: 'approved', solution: true)

      patch "#{base_url}/#{comment.id}", params: { status: 'hidden' }, headers: admin.create_new_auth_token, as: :json
      expect(comment.reload).to have_attributes(status: 'hidden', solution: false)
    end

    it 'no acepta un estado inventado' do
      comment = comment!
      patch "#{base_url}/#{comment.id}", params: { status: 'borrado' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:bad_request)
      expect(comment.reload.status).to eq('pending')
    end
  end

  it 'el portal informa cuántos pendientes tiene (para el menú)' do
    comment!
    comment!(status: 'approved')
    get "/api/v1/accounts/#{account.id}/portals/#{portal.slug}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['community_pending_count']).to eq(1)
  end
end
