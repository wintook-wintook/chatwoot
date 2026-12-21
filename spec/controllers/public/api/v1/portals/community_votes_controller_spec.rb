require 'rails_helper'

RSpec.describe 'Centro de ayuda · Comunidad (votos y «¿Te sirvió?»)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:portal) do
    create(:portal, slug: 'cliente-votos', account: account,
                    config: { allowed_locales: %w[es], community: { comments: true, moderation: 'before' } })
  end
  let(:article) { create(:article, portal: portal, account: account, author: agent, slug: 'como-votar') }
  let(:base) { "/hc/#{portal.slug}/articles/#{article.slug}" }
  let(:redis_keys) { [] }

  before do
    allow(Redis::Alfred).to receive(:incr).and_wrap_original do |original, key|
      redis_keys << key
      original.call(key)
    end
  end

  after { redis_keys.uniq.each { |key| Redis::Alfred.delete(key) } }

  def comment!(status: 'approved', email: 'otro@example.com')
    article.portal_comments.create!(portal: portal, body: 'Un comentario útil', author_name: 'Otro Usuario',
                                    author_email: email, status: status)
  end

  describe '👍 en comentarios' do
    it 'un visitante anónimo pone y quita su voto; otro visitante suma aparte' do
      comment = comment!
      post "#{base}/comments/#{comment.id}/vote"
      expect(response.parsed_body).to eq('id' => comment.id, 'voted' => true, 'votes_count' => 1)

      get "#{base}/comments"
      expect(response.parsed_body['my_votes']).to eq([comment.id])

      post "#{base}/comments/#{comment.id}/vote"
      expect(response.parsed_body).to include('voted' => false, 'votes_count' => 0)

      post "#{base}/comments/#{comment.id}/vote"
      cookies.delete('hc_voter')
      post "#{base}/comments/#{comment.id}/vote"
      expect(comment.reload.votes_count).to eq(2)
    end

    it 'no se vota un comentario que no está publicado' do
      comment = comment!(status: 'pending')
      post "#{base}/comments/#{comment.id}/vote"
      expect(response).to have_http_status(:not_found)
    end

    it 'nadie vota su propio comentario' do
      allow(SecureRandom).to receive(:random_number).and_return(123_456)
      post "/hc/#{portal.slug}/community/code", params: { name: 'Laura M', email: 'laura@example.com' }
      post "/hc/#{portal.slug}/community/verify", params: { name: 'Laura M', email: 'laura@example.com', code: '123456' }
      comment = comment!(email: 'laura@example.com')

      post "#{base}/comments/#{comment.id}/vote"
      expect(response).to have_http_status(:unprocessable_entity)
      expect(comment.reload.votes_count).to eq(0)
    end
  end

  describe '¿Te sirvió este artículo?' do
    it 'guarda una respuesta por persona, se puede cambiar y el motivo solo va con 👎' do
      post "#{base}/feedback", params: { value: 'up', reason: 'no debería guardarse' }
      expect(response.parsed_body).to eq('mine' => 'up')
      expect(ArticleFeedback.last).to have_attributes(value: 'up', reason: nil, account_id: account.id)

      post "#{base}/feedback", params: { value: 'down', reason: '  Faltan pasos para la firma ' }
      expect(ArticleFeedback.count).to eq(1)
      expect(ArticleFeedback.last).to have_attributes(value: 'down', reason: 'Faltan pasos para la firma')

      get "#{base}/comments"
      expect(response.parsed_body['feedback']).to eq('mine' => 'down')
    end

    it 'no acepta otro valor' do
      post "#{base}/feedback", params: { value: 'maybe' }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(ArticleFeedback.count).to eq(0)
    end

    it 'no existe si el portal no tiene la Comunidad prendida' do
      portal.update!(config: { allowed_locales: %w[es] })
      post "#{base}/feedback", params: { value: 'up' }
      expect(response).to have_http_status(:not_found)
    end
  end
end
