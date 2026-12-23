require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F3: importar los temas del foro como artículos de «Guías de Dali».
RSpec.describe PortalForum::Importer do
  # Foro falso en memoria: categorías, temas por categoría y cada tema.
  let(:fake_forum) do
    Class.new do
      attr_accessor :listing, :posts, :broken

      def initialize
        @listing = {}
        @posts = {}
      end

      def categories = [{ id: 9, name: 'Soporte', slug: 'soporte', about_topic_id: 48 }]

      def topics(category)
        raise PortalForum::Client::Error, 'el foro respondió con error 500' if broken

        listing.fetch(category[:id], []).map { |id| summary(id) }
      end

      def topic(id)
        raise PortalForum::Client::NotFound, 'no está' unless posts.key?(id)

        summary(id).merge(tags: ['cliente'], post: { id: id * 10, version: posts[id][:version], cooked: posts[id][:html],
                                                     username: 'Leobardo' })
      end

      def summary(id)
        { id: id, title: posts.dig(id, :title) || "Tema #{id}", slug: "tema-#{id}", category_id: 9,
          url: "https://foro.ejemplo.com/t/tema-#{id}/#{id}" }
      end
    end.new
  end
  let(:fake_copier) do
    Class.new do
      attr_reader :known, :failed

      def initialize(known)
        @known = known.dup
        @failed = []
      end

      def call(url) = (@known[url] ||= "https://sistema/copia/#{File.basename(url)}")
    end
  end
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:dali) do
    create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug,
                    config: { allowed_locales: %w[es], default_locale: 'es' })
  end

  before do
    dali.update_forum!(url: 'https://foro.ejemplo.com', author_id: agent.id, status: 'published',
                       categories: [{ forum_id: 9, name: 'Soporte' }])
    fake_forum.listing[9] = [1, 2]
    fake_forum.posts[1] = { title: 'Agregar contacto', version: 1,
                            html: '<p>Ve a Clientes. Antes lee <a href="https://foro.ejemplo.com/t/tema-2/2">esto</a>.</p>' \
                                  '<img src="/uploads/default/original/a.png" alt="paso">' }
    fake_forum.posts[2] = { title: 'Conectar OpenAI', version: 1, html: '<p>Pega tu llave.</p>' }
  end

  def run(**) = described_class.new(dali.reload, client: fake_forum, copier: ->(known) { fake_copier.new(known) }, **).call

  def article(id) = dali.articles.find_by("meta -> 'forum' ->> 'topic_id' = ?", id.to_s)

  it 'crea los artículos en una categoría nueva, ligados entre sí y con las imágenes copiadas' do
    result = run

    expect(result.counts).to include(created: 2, failed: 0)
    first = article(1)
    expect(first).to have_attributes(title: 'Agregar contacto', status: 'published', author_id: agent.id,
                                     slug: 'foro-1-tema-1', locale: 'es')
    expect(first.content).to include('[esto](/hc/ayuda-dali/articles/foro-2-tema-2)', '![paso](https://sistema/copia/a.png)')
    expect(first.description).to eq('Ve a Clientes. Antes lee esto.')
    expect(first.category).to have_attributes(name: 'Soporte', slug: 'foro-soporte', locale: 'es')
  end

  it 'guarda de dónde viene, NO lo vuelve guía de Dali, recuerda la categoría creada y deja el resumen' do
    run
    first = article(1)
    expect(first.forum_source).to include('topic_id' => 1, 'post_version' => 1, 'author' => 'Leobardo',
                                          'images' => { 'https://foro.ejemplo.com/uploads/default/original/a.png' => 'https://sistema/copia/a.png' })
    expect(first.meta).not_to have_key('guide_key')
    expect(first.dali_guide?).to be(false)
    expect(dali.reload.forum['categories'].first['category_id']).to eq(first.category_id)
    expect(dali.forum_last_run).to include('created' => 2, 'failed' => 0)
  end

  it 'la segunda vez no cambia nada si el foro no cambió, y actualiza lo que cambió respetando el estado' do
    run
    article(2).update!(status: :draft)
    expect(run.counts).to include(unchanged: 2, created: 0, updated: 0)

    fake_forum.posts[2] = { title: 'Conectar OpenAI (nuevo)', version: 2, html: '<p>Pega tu llave nueva.</p>' }
    expect(run.counts).to include(updated: 1, unchanged: 1)
    expect(article(2)).to have_attributes(title: 'Conectar OpenAI (nuevo)', status: 'draft')
    expect(Category.where(slug: 'foro-soporte').count).to eq(1)
  end

  it 'lo editado aquí no se sobrescribe (D4), salvo que se fuerce ese tema' do
    run
    article(1).update!(content: 'Corregido a mano')
    expect(article(1).forum_local_edit?).to be(true)

    fake_forum.posts[1][:version] = 2
    result = run
    expect(result.counts[:skipped]).to eq(1)
    expect(result.details).to include(hash_including('action' => 'skipped', 'topic_id' => 1, 'message' => 'editado aquí'))
    expect(article(1).content).to eq('Corregido a mano')

    run(force_topic_ids: [1])
    expect(article(1).content).to start_with('Ve a Clientes')
    expect(article(1).forum_local_edit?).to be(false)
  end

  it 'archiva lo que ya no está en el foro y lo regresa si vuelve (D8)' do
    run
    fake_forum.listing[9] = [1]
    expect(run.counts[:archived]).to eq(1)
    expect(article(2)).to be_archived

    fake_forum.listing[9] = [1, 2]
    fake_forum.posts[2][:version] = 3
    run
    expect(article(2)).to be_published
  end

  it 'archiva el tema que salió en la lista pero ya no se puede abrir' do
    run
    fake_forum.posts.delete(2)
    expect(run.counts[:archived]).to eq(1)
    expect(article(2).forum_source['archived_by_import']).to be(true)
  end

  it 'si el foro falla al leer una categoría, no archiva nada de ella y lo dice' do
    run
    fake_forum.broken = true
    result = run
    expect(result.counts[:archived]).to eq(0)
    expect(result.errors.first).to include('Soporte', 'no se archivó nada')
    expect(dali.articles.archived.count).to eq(0)
  end

  it 'el publicador de guías no archiva los artículos del foro' do
    run
    Assistant::GuidePublisher.new(portal: dali.reload, author: agent, guides: []).call
    expect(article(1)).to be_published
  end

  it 'acepta temas largos como las guías (hasta 60,000 caracteres)' do
    fake_forum.posts[1][:html] = "<p>#{'a' * 25_000}</p>"
    expect(run.counts[:created]).to eq(2)
  end

  it 'necesita la configuración completa y el portal de Dali' do
    dali.update_forum!(url: 'https://foro.ejemplo.com')
    expect { run }.to raise_error(described_class::Error, /falta configurar/)
  end
end
