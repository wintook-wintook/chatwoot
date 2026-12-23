require 'rails_helper'

RSpec.describe 'Centro de ayuda · Comunidad (código por correo)', type: :request do
  let(:account) { create(:account) }
  let(:portal) do
    create(:portal, slug: 'cliente-codigo', account: account, name: 'Ayuda Demo',
                    config: { allowed_locales: %w[es], community: { comments: true } })
  end
  let(:redis_keys) { [] }

  before do
    allow(Redis::Alfred).to receive(:incr).and_wrap_original do |original, key|
      redis_keys << key
      original.call(key)
    end
    allow(SecureRandom).to receive(:random_number).and_return(4_321)
  end

  after do
    redis_keys.uniq.each { |key| Redis::Alfred.delete(key) }
    Redis::Alfred.delete("#{PortalCommunity::EmailCode.new(portal, 'ana@example.com').send(:base)}:code")
  end

  def ask(email: 'ana@example.com', name: 'Ana López')
    post "/hc/#{portal.slug}/community/code", params: { name: name, email: email }
  end

  def confirm(code, email: 'ana@example.com')
    post "/hc/#{portal.slug}/community/verify", params: { name: 'Ana López', email: email, code: code }
  end

  it 'manda el código por correo con el nombre del portal' do
    expect { ask }.to have_enqueued_mail(PortalCommunityMailer, :verification_code)
    expect(response).to have_http_status(:ok)

    mail = PortalCommunityMailer.with(account: account, portal: portal, email: 'ana@example.com', name: 'Ana', code: '004321')
                                .verification_code
    expect(mail.to).to eq(['ana@example.com'])
    expect(mail.subject).to include('004321', 'Ayuda Demo')
  end

  it 'rechaza un correo mal escrito o sin nombre' do
    ask(email: 'no-es-correo')
    expect(response).to have_http_status(:unprocessable_entity)
    ask(name: ' ')
    expect(response.parsed_body['error']).to eq('name')
  end

  it 'el código equivocado no identifica; el correcto sí, y deja de servir después' do
    ask
    confirm('000000')
    expect(response.parsed_body['result']).to eq('wrong')

    confirm('004321')
    expect(response.parsed_body['viewer']).to eq('identified' => true, 'name' => 'Ana López', 'via' => 'email')

    confirm('004321')
    expect(response.parsed_body['result']).to eq('expired')
  end

  it 'corta tras 5 intentos fallidos y tras 3 envíos' do
    ask
    results = Array.new(6) { confirm('111111') && response.parsed_body['result'] }
    expect(results.last).to eq('too_many')

    2.times { ask }
    expect(response).to have_http_status(:ok)
    ask
    expect(response).to have_http_status(:too_many_requests)
  end

  it 'no existe si el portal no tiene comentarios' do
    portal.update!(config: { allowed_locales: %w[es] })
    ask
    expect(response).to have_http_status(:not_found)
  end
end
