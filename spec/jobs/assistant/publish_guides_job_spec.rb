require 'rails_helper'

# docs/mejoras_agente_soporte_plan.md F6
RSpec.describe Assistant::PublishGuidesJob do
  let(:account) { create(:account).tap { |a| create(:user, account: a, role: :administrator) } }
  let(:guide) do
    Assistant::Guides::Guide.new(key: 'prueba_f6', title: 'Prueba', areas: [], keywords: %w[prueba], pages: [], sources: [],
                                 body: "## Para qué\nTexto nuevo.", reviewed: '2026-12-01')
  end
  let!(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account, config: { allowed_locales: %w[es] }) }

  before { allow(Assistant::Guides).to receive_messages(load_files: [guide], broken_files: []) }

  it 'publica las guías y no pisa una revisión posterior del portal' do
    described_class.perform_now
    article = portal.articles.find_by(slug: 'kontrolya-prueba-f6')
    expect(article).to be_published

    article.update!(content: 'Más nuevo', meta: article.meta.merge('reviewed' => '2026-12-20'))
    described_class.perform_now
    expect(article.reload.content).to eq('Más nuevo')
  end

  it 'con una guía rota no publica ni archiva nada' do
    allow(Assistant::Guides).to receive(:broken_files).and_return(['agenda.md: error'])
    expect { described_class.perform_now }.not_to(change { portal.articles.count })
  end
end
