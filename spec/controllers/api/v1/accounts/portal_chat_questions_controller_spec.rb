require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::PortalChatQuestions (reporte del chat del Centro de ayuda)', type: :request do
  let(:account) { create(:account) }
  let!(:lost) { exchange!('¿Cómo cambio el idioma?', answered: false) }
  let!(:bad) { exchange!('¿Cómo timbro?', answered: true, rating: 'down', reason: 'No dice dónde', article_ids: [article.id]) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:portal) { create(:portal, slug: 'portal-chat', account: account, config: { allowed_locales: %w[es] }) }
  let(:article) { create(:article, portal: portal, account: account, author: admin, title: 'Facturas') }
  let(:chat) { PortalChat.create!(portal: portal, visitor_key: 'v1', author_name: 'Laura Méndez') }
  let(:url) { "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/chat_questions" }

  def exchange!(question, answered:, rating: nil, reason: nil, article_ids: [])
    chat.messages.create!(role: 'user', content: question)
    chat.messages.create!(role: 'assistant', content: "Respuesta a #{question}", answered: answered, rating: rating,
                          reason: reason, article_ids: article_ids)
  end

  before { exchange!('¿Cómo facturo?', answered: true, rating: 'up', article_ids: [article.id]) }

  it 'lista sin respuesta y con 👎, cada una con su pregunta, motivo y artículos' do
    get url, headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['meta']['counts']).to eq('unanswered' => 1, 'down' => 1)
    expect(body['payload'].first).to include('id' => lost.id, 'question' => '¿Cómo cambio el idioma?', 'articles' => [],
                                             'author_name' => 'Laura Méndez')

    get url, params: { view: 'down' }, headers: admin.create_new_auth_token
    row = response.parsed_body['payload'].first
    expect(row).to include('id' => bad.id, 'question' => '¿Cómo timbro?', 'reason' => 'No dice dónde')
    expect(row['articles'].first).to include('id' => article.id, 'title' => 'Facturas')
  end

  it '«Ya lo revisé» la saca de la lista y guarda quién' do
    patch "#{url}/#{bad.id}", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(bad.reload).to have_attributes(reviewed_by_id: admin.id)
    get url, params: { view: 'down' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'no deja ver ni revisar a un agente sin permiso ni lo de otro portal' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)

    other = create(:portal, slug: 'otro-portal', account: account)
    patch "/api/v1/accounts/#{account.id}/portals/#{other.slug}/chat_questions/#{bad.id}", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'Valoraciones suma los 👍/👎 del chat de los artículos citados' do
    get "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/article_feedbacks", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].first).to include('up' => 0, 'down' => 0, 'chat_up' => 1, 'chat_down' => 1)
  end
end
