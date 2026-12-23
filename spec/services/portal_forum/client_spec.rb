require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F1: lectura del foro Discourse (sin red: WebMock).
RSpec.describe PortalForum::Client do
  let(:base) { 'https://foro.ejemplo.com' }
  let(:waits) { [] }
  let(:client) { described_class.new("#{base}/", pause: 0.5, sleeper: ->(seconds) { waits << seconds }) }
  let(:soporte) { { id: 9, slug: 'soporte', about_topic_id: 48 } }

  # json(id: 1, …) o json({ … }): el contenido llega como argumentos con nombre.
  def json(body = nil, status: 200, headers: {}, **content)
    { status: status, body: (body || content).to_json, headers: { 'Content-Type' => 'application/json' }.merge(headers) }
  end

  def topic_item(id, category_id: 9)
    { id: id, title: "Tema #{id}", slug: "tema-#{id}", category_id: category_id,
      created_at: '2026-01-01T00:00:00Z', visible: true }
  end

  it 'categorías: anota cuál es su tema «Acerca de…»' do
    stub_request(:get, "#{base}/categories.json?include_subcategories=true")
      .to_return(json(category_list: { categories: [{ id: 9, name: 'Soporte', slug: 'soporte', topic_count: 3,
                                                      topic_url: '/t/acerca-de-la-categoria-soporte/48' }] }))
    expect(client.categories.first).to include(id: 9, about_topic_id: 48, private: false)
  end

  it 'temas: recorre todas las páginas, sin el «Acerca de…» ni los de otras categorías, y espera entre peticiones' do
    stub_request(:get, "#{base}/c/soporte/9.json?no_subcategories=true&page=0")
      .to_return(json(topic_list: { topics: [topic_item(48), topic_item(1), topic_item(2, category_id: 21)],
                                    more_topics_url: '/c/soporte/9?page=1' }))
    stub_request(:get, "#{base}/c/soporte/9.json?no_subcategories=true&page=1")
      .to_return(json(topic_list: { topics: [topic_item(3)] }))

    topics = client.topics(soporte).to_a
    expect(topics.pluck(:id)).to eq([1, 3])
    expect(topics.first).to include(title: 'Tema 1', url: "#{base}/t/tema-1/1")
    expect(waits).to eq([0.5])
  end

  it 'tema: su primer mensaje en HTML, la versión y las etiquetas (texto u objeto)' do
    stub_request(:get, "#{base}/t/830.json")
      .to_return(json(id: 830, title: 'Agregar contacto', slug: 'agregar-contacto', category_id: 14, visible: true,
                      tags: ['cliente', { name: 'contacto' }],
                      post_stream: { posts: [{ id: 836, post_number: 1, version: 3, updated_at: '2026-11-17T17:24:30Z',
                                               cooked: '<p>Hola</p>', username: 'Leobardo' }] }))
    topic = client.topic(830)
    expect(topic).to include(id: 830, category_id: 14, tags: %w[cliente contacto])
    expect(topic[:post]).to include(id: 836, version: 3, cooked: '<p>Hola</p>', username: 'Leobardo')
  end

  it 'tema borrado (404) u oculto: NotFound, para archivarlo (D8)' do
    stub_request(:get, "#{base}/t/5.json").to_return(status: 404)
    stub_request(:get, "#{base}/t/6.json")
      .to_return(json(id: 6, post_stream: { posts: [{ id: 1, post_number: 1, hidden: true }] }))
    expect { client.topic(5) }.to raise_error(described_class::NotFound)
    expect { client.topic(6) }.to raise_error(described_class::NotFound)
  end

  it 'una llave rechazada (403) NO es «ya no está»: detiene todo en lugar de archivar' do
    stub_request(:get, "#{base}/t/7.json").to_return(status: 403)
    expect { client.topic(7) }.to raise_error(described_class::Error) { |e| expect(e).not_to be_a(described_class::NotFound) }
  end

  it 'si el foro pide esperar (429) respeta su Retry-After y vuelve a intentar' do
    stub_request(:get, "#{base}/t/8.json")
      .to_return({ status: 429, headers: { 'Retry-After' => '7' } },
                 json(id: 8, post_stream: { posts: [{ id: 1, post_number: 1, cooked: 'x' }] }))
    expect(client.topic(8)[:id]).to eq(8)
    expect(waits).to eq([7, 0.5])
  end

  it 'deja de intentar después de varias esperas' do
    stub_request(:get, "#{base}/t/9.json").to_return(status: 429, headers: { 'Retry-After' => '999' })
    expect { client.topic(9) }.to raise_error(described_class::Error, /esperar/)
    expect(waits.count(described_class::MAX_WAIT)).to eq(described_class::RETRIES)
  end
end
