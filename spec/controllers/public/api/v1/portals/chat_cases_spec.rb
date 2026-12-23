require 'rails_helper'

# docs/centro_ayuda_casos_plan.md — el chat del portal levanta un caso cuando ya no quedan intentos.
RSpec.describe 'Centro de ayuda · caso cuando el chat no sirvió', type: :request do
  let(:account) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:requester) { create(:user, account: account) }
  let(:case_type) { CaseType.ensure_defaults_for(account).first }
  let(:case_on) { true }
  let(:retries) { 1 }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                    config: { allowed_locales: %w[es], default_locale: 'es',
                              community: { chat: true, chat_retries: retries,
                                           case: { enabled: case_on, case_type_id: case_type.id, mode: 'customer',
                                                   requester_id: requester.id } } })
  end
  let(:user) { create(:user, account: create(:account), name: 'Pedro Ramírez') }
  let(:url) { "/hc/#{portal.slug}/chat" }
  let(:redis_keys) { [] }
  let(:good) { PortalCommunity::ChatAnswer::Result.new(content: 'Ve a Ventas › Facturas.', article_ids: [], answered: true) }
  let(:none) { PortalCommunity::ChatAnswer::Result.new(content: 'No encontré otra.', article_ids: [], answered: false) }

  before do
    allow(Redis::Alfred).to receive(:incr).and_wrap_original do |original, key|
      redis_keys << key
      original.call(key)
    end
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return(good) # rubocop:disable RSpec/AnyInstance
    # docs/preguntas_de_mi_cuenta_plan.md F1b: en el portal de Dali con sesión contesta DaliAnswer; aquí se prueban los
    # casos con el modelo de artículos detrás, como si usara solo guías.
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:answer) do |dali, question, history: []| # rubocop:disable RSpec/AnyInstance
      guides = PortalCommunity::ChatAnswer.new(portal: portal).answer(question, history: history, article: dali.article)
      PortalCommunity::DaliAnswer::Result.new(content: guides.content, article_ids: guides.article_ids, answered: guides.answered,
                                              failed: guides.failed, support: false, choices: [])
    end
    cookies['cw_d_session_info'] = user.create_new_auth_token.to_json
  end

  after { redis_keys.uniq.each { |key| Redis::Alfred.delete(key) } }

  def ask
    post "#{url}/messages", params: { question: '¿Cómo facturo?' }
    response.parsed_body.dig('message', 'id')
  end

  def rate(id, value, reason = '')
    post "#{url}/messages/#{id}/rating", params: { value: value, reason: reason }
    response.parsed_body
  end

  it 'el portal de Dali siempre guarda el caso como interno (D3) y el chat sabe que está prendido' do
    expect(portal.chat_case['mode']).to eq('internal')
    get url
    expect(response.parsed_body['chat_case']).to be(true)
  end

  it 'mientras quedan intentos no levanta nada; al acabarse, con el motivo lo levanta y lo avisa sin folio' do
    id = ask
    expect(rate(id, 'down')).to include('retry' => true, 'case' => nil)

    post "#{url}/messages/#{id}/retry"
    retry_id = response.parsed_body.dig('message', 'id')
    expect { rate(retry_id, 'down') }.to have_enqueued_job(PortalCommunity::ChatCaseJob).with(retry_id)
    expect(CaseTicket.count).to eq(0)

    body = rate(retry_id, 'down', 'No dice cómo timbrar')
    expect(body['case']).to eq('mode' => 'internal', 'folio' => nil)
    ticket = CaseTicket.sole
    expect(ticket).to have_attributes(origin: 'internal', requester_id: requester.id)
    expect(ticket.description).to include('No dice cómo timbrar', 'Pedro Ramírez')
    expect(PortalChatMessage.find(id).case_ticket_id).to eq(ticket.id)
  end

  it 'una pregunta levanta un solo caso y al recargar el chat sabe que ya lo tiene' do
    id = ask
    rate(id, 'down')
    post "#{url}/messages/#{id}/retry"
    retry_id = response.parsed_body.dig('message', 'id')
    rate(retry_id, 'down', 'No dice cómo timbrar')
    rate(retry_id, 'down', 'otra vez')

    expect(CaseTicket.count).to eq(1)
    get url
    expect(response.parsed_body['messages'].find { |m| m['id'] == id }['has_case']).to be(true)
  end

  it '«no encontré otra respuesta» también lo deja listo para el motivo' do
    id = ask
    rate(id, 'down')
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return(none) # rubocop:disable RSpec/AnyInstance
    expect { post "#{url}/messages/#{id}/retry" }.to have_enqueued_job(PortalCommunity::ChatCaseJob)

    expect(rate(id, 'down', 'Faltó el paso del sello')['case']).to be_present
    expect(CaseTicket.sole.description).to include('Faltó el paso del sello')
  end

  describe 'cuando el chat de plano no supo (D2)' do
    let(:good) { none }

    it 'agenda el caso aunque nadie califique' do
      expect { ask }.to have_enqueued_job(PortalCommunity::ChatCaseJob)
    end
  end

  describe 'con el caso apagado' do
    let(:case_on) { false }

    it 'no agenda ni levanta nada' do
      id = ask
      expect { rate(id, 'down', 'nada') }.not_to have_enqueued_job(PortalCommunity::ChatCaseJob)
      post "#{url}/messages/#{id}/retry"
      expect { rate(response.parsed_body.dig('message', 'id'), 'down', 'nada') }.not_to change(CaseTicket, :count)
    end
  end
end
