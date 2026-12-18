# frozen_string_literal: true

require 'rails_helper'

# Guías del repo → artículos del Centro de ayuda global (un portal para todos los clientes).
RSpec.describe Assistant::GuidePublisher do
  let(:account) { create(:account) }
  # Los slugs de artículo son únicos en toda la base y la de pruebas es la de desarrollo
  # (que ya tiene el portal publicado): cada ejemplo usa su propio prefijo.
  let(:prefix) { "spec#{SecureRandom.hex(3)}-" }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:portal) { described_class.create_portal!(account: account) }

  def guide(key, title: key.titleize, areas: ['agenda'], body: "## Para qué sirve\nTexto de #{key}.", **extra)
    Assistant::Guides::Guide.new(key: key, title: title, areas: areas, body: body,
                                 **{ keywords: %w[uno dos], pages: [], sources: [] }.merge(extra))
  end

  def publish(guides)
    described_class.new(portal: portal, guides: guides).call
  end

  around do |example|
    ClimateControl.modify(PLATFORM_HELP_PORTAL_SLUG: "ayuda-spec-#{SecureRandom.hex(3)}", FRONTEND_URL: 'https://app.test') do
      example.run
    end
  end

  before { stub_const("#{described_class}::SLUG_PREFIX", prefix) }

  it 'usa el portal «ayuda-dali» si no se indica otro' do
    ClimateControl.modify(PLATFORM_HELP_PORTAL_SLUG: nil) do
      expect(described_class.portal_slug).to eq('ayuda-dali')
    end
  end

  it 'crea un artículo publicado por guía, en la categoría de su área' do
    result = publish([guide('agenda'), guide('dali', areas: []), guide('casos', category: 'Primeros pasos')])
    expect(result.created).to eq(%w[agenda dali casos])

    agenda = portal.articles.find_by(slug: "#{prefix}agenda")
    expect(agenda).to have_attributes(title: 'Agenda', status: 'published', locale: 'es', author_id: admin.id,
                                      content: "## Para qué sirve\nTexto de agenda.")
    expect(agenda.category.name).to eq('Agenda')
    expect(portal.articles.find_by(slug: "#{prefix}dali").category.name).to eq('Primeros pasos')
    expect(portal.articles.find_by(slug: "#{prefix}casos").category.name).to eq('Primeros pasos')
  end

  it 'no toca lo que no cambió y actualiza lo que sí' do
    publish([guide('agenda'), guide('dali', areas: [])])
    result = publish([guide('agenda', body: "## Para qué sirve\nNuevo."), guide('dali', areas: [])])
    expect(result.updated).to eq(['agenda'])
    expect(result.unchanged).to eq(['dali'])
    expect(portal.articles.find_by(slug: "#{prefix}agenda").content).to include('Nuevo.')
  end

  it 'archiva el artículo de una guía que ya no existe' do
    publish([guide('agenda'), guide('vieja')])
    result = publish([guide('agenda')])
    expect(result.archived).to eq(['vieja'])
    expect(portal.articles.find_by(slug: "#{prefix}vieja")).to be_archived
  end

  it 'da el enlace público del artículo para que Dali lo comparta' do
    portal
    publish([guide('agenda')])
    expect(described_class.article_url('agenda')).to eq("https://app.test/hc/#{portal.slug}/articles/#{prefix}agenda")
    expect(described_class.article_url('no-existe')).to be_nil
  end

  it 'guarda en meta toda la cabecera de la guía, con todas sus palabras clave' do
    keywords = (1..12).map { |n| "palabra#{n}" }
    publish([guide('agenda', areas: %w[agenda sales], keywords: keywords, pages: %w[agenda],
                             sources: ['app/models/agenda*.rb'], reviewed: '2026-11-14')])

    meta = portal.articles.find_by(slug: "#{prefix}agenda").meta
    expect(meta).to eq('guide_key' => 'agenda', 'areas' => %w[agenda sales], 'keywords' => keywords,
                       'tags' => keywords.first(10), 'pages' => %w[agenda], 'sources' => ['app/models/agenda*.rb'],
                       'reviewed' => '2026-11-14')
  end

  it 'marca como actualizada la guía a la que solo le cambió la cabecera' do
    publish([guide('agenda')])
    expect(publish([guide('agenda')]).unchanged).to eq(['agenda'])
    expect(publish([guide('agenda', areas: %w[sales])]).updated).to eq(['agenda'])
  end

  it 'guarda de qué guía es parte y el portal la lee igual' do
    publish([guide('general'), guide('parte', part_of: 'general')])
    expect(portal.articles.find_by(slug: "#{prefix}general").meta).not_to have_key('part_of')
    expect(Assistant::GuidePortalSource.load.to_h { |g| [g.key, g.part_of] }).to eq('general' => nil, 'parte' => 'general')
  end

  it 'acepta guías largas, hasta DaliGuideArticle::MAX_CONTENT' do
    max = DaliGuideArticle::MAX_CONTENT
    result = publish([guide('larga', body: 'a' * max), guide('enorme', body: 'a' * (max + 1))])
    expect(result.created).to eq(['larga'])
    expect(result.failed).to contain_exactly(a_string_starting_with('enorme: '))
  end

  it 'deja el tope general en los artículos de los demás portales' do
    other = create(:portal, account_id: account.id)
    article = build(:article, portal: other, account_id: account.id, author_id: admin.id, content: 'a' * 20_001)
    expect(article).not_to be_valid
    expect(article.errors[:content]).to be_present
  end

  it 'publica las guías reales del repo sin errores' do
    result = described_class.new(portal: portal).call
    files = Assistant::Guides.load_files
    expect(result.failed).to be_empty
    expect(result.created.size).to eq(files.size)
    expect(Assistant::Guides.all.map(&:key)).to match_array(files.map(&:key))
  end
end
