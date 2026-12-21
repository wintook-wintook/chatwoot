require 'rails_helper'

RSpec.describe PortalCommunity::DaliGap do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:dali) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account) }
  let(:client_portal) { create(:portal, slug: 'cliente', account: account) }

  def answer_in(portal, answered:, article_ids: [], rating: nil, reason: nil)
    chat = PortalChat.create!(portal: portal, visitor_key: 'v', user: user)
    chat.messages.create!(role: 'user', content: '¿Cómo configuro WhatsApp?')
    chat.messages.create!(role: 'assistant', content: 'No encontré eso.', answered: answered, article_ids: article_ids,
                          rating: rating, reason: reason)
  end

  it 'en el portal de Dali registra lo que no supo como pregunta sin respuesta' do
    described_class.unanswered(dali, answer_in(dali, answered: false))
    expect(AssistantGuideGap.last).to have_attributes(question: '¿Cómo configuro WhatsApp?', reason: 'no_guide', user_id: user.id,
                                                      page: described_class::PAGE)
  end

  it 'un 👎 a una respuesta que sí contestó entra como «la guía no lo cubre», con el motivo' do
    article = create(:article, portal: dali, account: account, author: user, meta: { 'guide_key' => 'bandejas_integraciones' })
    message = answer_in(dali, answered: true, article_ids: [article.id], rating: 'down', reason: 'Faltan los pasos')
    described_class.rating_changed(dali, message)
    expect(AssistantGuideGap.last).to have_attributes(reason: 'not_covered', guide_key: 'bandejas_integraciones')
    expect(AssistantGuideGap.last.answer).to include('👎 Faltan los pasos')
  end

  it 'no registra nada en portales de clientes ni dos veces el mismo «no supe»' do
    described_class.unanswered(client_portal, answer_in(client_portal, answered: false))
    described_class.rating_changed(dali, answer_in(dali, answered: false, rating: 'down'))
    expect(AssistantGuideGap.count).to eq(0)
  end

  it 'un 👎 cuenta una sola vez aunque después llegue el motivo, y se descuenta si cambia a 👍' do
    message = answer_in(dali, answered: true, rating: 'down')
    described_class.rating_changed(dali, message)
    message.update!(reason: 'Faltan los pasos')
    described_class.rating_changed(dali, message)
    gap = AssistantGuideGap.sole
    expect(gap.occurrences).to eq(1)
    expect(gap.answer).to include('👎 Faltan los pasos')

    message.update!(rating: 'up', reason: nil)
    described_class.rating_changed(dali, message)
    expect(AssistantGuideGap.count).to eq(0)
  end

  it 'al cambiar a 👍 solo resta lo suyo, y un 👎 que no contó (porque se volvió a buscar) no resta nada' do
    first = answer_in(dali, answered: true, rating: 'down')
    second = answer_in(dali, answered: true, rating: 'down')
    described_class.rating_changed(dali, first)
    described_class.rating_changed(dali, second, final: false)
    expect(second.reload.gap_counted).to be(false)
    second.update!(rating: 'up')
    described_class.rating_changed(dali, second)
    expect(AssistantGuideGap.sole.occurrences).to eq(1)
  end
end
