require 'rails_helper'

RSpec.describe 'Centro de ayuda · Comunidad (comentarios públicos)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:community) { { 'comments' => true, 'moderation' => 'before' } }
  let(:portal) { create(:portal, slug: 'cliente-demo', account: account, config: { allowed_locales: %w[es], community: community }) }
  let(:article) { create(:article, portal: portal, account: account, author: agent, slug: 'como-empezar') }
  let(:comments_url) { "/hc/#{portal.slug}/articles/#{article.slug}/comments" }
  let(:redis_keys) { [] }

  before do
    allow(Redis::Alfred).to receive(:incr).and_wrap_original do |original, key|
      redis_keys << key
      original.call(key)
    end
  end

  after { redis_keys.uniq.each { |key| Redis::Alfred.delete(key) } }

  # Confirma el correo con el flujo real (código por correo) y deja la cookie en la sesión de la prueba.
  def identify(email: 'laura@example.com', name: 'Laura Martínez')
    allow(SecureRandom).to receive(:random_number).and_return(123_456)
    post "/hc/#{portal.slug}/community/code", params: { name: name, email: email }
    post "/hc/#{portal.slug}/community/verify", params: { name: name, email: email, code: '123456' }
    expect(response).to have_http_status(:ok)
  end

  def comment!(status:, **attrs)
    article.portal_comments.create!({ portal: portal, body: 'Comentario de alguien', author_name: 'Otro Usuario',
                                      author_email: 'otro@example.com', status: status }.merge(attrs))
  end

  it 'no existe si el portal no prendió los comentarios' do
    portal.update!(config: { allowed_locales: %w[es] })
    get comments_url
    expect(response).to have_http_status(:not_found)
  end

  it 'no muestra la sección en el artículo si está apagada, y sí cuando está prendida' do
    allow(Webpacker.manifest).to receive(:lookup!).and_return('/packs/fake.js')
    portal.update!(custom_domain: 'www.example.com')
    get "/hc/#{portal.slug}/articles/#{article.slug}"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('id="cw-hc-community"', 'data-article-slug="como-empezar"')

    portal.update!(config: { allowed_locales: %w[es] })
    get "/hc/#{portal.slug}/articles/#{article.slug}"
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('cw-hc-community')
  end

  it 'al visitante anónimo le muestra solo los aprobados y le pide su correo' do
    approved = comment!(status: 'approved')
    comment!(status: 'pending')
    comment!(status: 'rejected')
    comment!(status: 'approved', parent: approved, body: 'Una respuesta')

    get comments_url
    body = response.parsed_body
    expect(body['viewer']).to eq('identified' => false, 'needs' => 'email')
    expect(body['comments'].pluck('id')).to eq([approved.id])
    expect(body['comments'].first['author']).to eq('Otro U.')
    expect(body['comments'].first['replies'].size).to eq(1)
    expect(response.body).not_to include('otro@example.com')
  end

  it 'sin identificarse no puede escribir' do
    post comments_url, params: { kind: 'opinion', body: 'Hola a todos' }
    expect(response).to have_http_status(:unauthorized)
    expect(PortalComment.count).to eq(0)
  end

  it 'con el correo confirmado escribe un comentario pendiente que solo él ve' do
    identify
    post comments_url, params: { kind: 'solution', body: 'Revisa que el correo esté verificado' }
    expect(response).to have_http_status(:created)

    comment = PortalComment.last
    expect(comment).to have_attributes(kind: 'solution', status: 'pending', author_email: 'laura@example.com',
                                       author_name: 'Laura Martínez', account_id: account.id)

    get comments_url
    mine = response.parsed_body['comments'].first
    expect(mine).to include('id' => comment.id, 'status' => 'pending', 'mine' => true)

    delete "/hc/#{portal.slug}/community/identity"
    get comments_url
    expect(response.parsed_body['comments']).to be_empty
  end

  describe 'con moderación «después»' do
    let(:community) { { 'comments' => true, 'moderation' => 'after' } }

    it 'publica de inmediato' do
      identify
      post comments_url, params: { kind: 'opinion', body: 'Muy claro, gracias' }
      expect(PortalComment.last.status).to eq('approved')
    end
  end

  it 'solo deja responder a comentarios aprobados' do
    identify
    pending = comment!(status: 'pending')
    post comments_url, params: { body: 'Respuesta', parent_id: pending.id }
    expect(response).to have_http_status(:unprocessable_entity)

    approved = comment!(status: 'approved')
    post comments_url, params: { body: 'Respuesta', parent_id: approved.id }
    expect(response).to have_http_status(:created)
    expect(PortalComment.last.parent_id).to eq(approved.id)
  end

  it 'limita los comentarios por persona' do
    identify
    statuses = Array.new(6) do |i|
      post comments_url, params: { body: "Comentario número #{i}" }
      response.status
    end
    expect(statuses.last(2)).to eq([201, 429])
  end

  it 'no acepta un texto vacío' do
    identify
    post comments_url, params: { body: ' ' }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  describe 'portal de Dali (solo con sesión del panel)' do
    let(:portal) do
      create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                      config: { allowed_locales: %w[es], community: community })
    end
    let(:user) { create(:user, account: create(:account), name: 'Pedro Ramírez') }

    it 'sin sesión pide iniciar sesión y no acepta el correo' do
      get comments_url
      expect(response.parsed_body['viewer']).to eq('identified' => false, 'needs' => 'login')

      post "/hc/#{portal.slug}/community/code", params: { name: 'Pedro', email: 'pedro@example.com' }
      expect(response).to have_http_status(:not_found)
    end

    it 'con la sesión del panel comenta como ese usuario' do
      cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
      get comments_url
      expect(response.parsed_body['viewer']).to include('identified' => true, 'name' => 'Pedro Ramírez', 'via' => 'session')

      post comments_url, params: { kind: 'question', body: '¿Se puede copiar el vendedor?' }
      expect(response).to have_http_status(:created)
      expect(PortalComment.last).to have_attributes(user_id: user.id, kind: 'question')
    end

    it 'una sesión con token falso no cuenta' do
      token = user.create_new_auth_token.merge('access-token' => 'falso')
      cookies['cw_d_session_info'] = token.to_json
      post comments_url, params: { body: 'Intento' }
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
