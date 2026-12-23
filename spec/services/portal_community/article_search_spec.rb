require 'rails_helper'

RSpec.describe PortalCommunity::ArticleSearch do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:portal) do
    create(:portal, slug: 'cliente-busca', account: account, config: { allowed_locales: %w[es], community: { comments: true } })
  end
  let!(:billing) do
    create(:article, portal: portal, account: account, author: agent, title: 'Facturación electrónica',
                     content: 'Timbrar facturas.', meta: { 'tags' => %w[factura timbrar] })
  end

  it 'encuentra el artículo, tolera faltas de ortografía y no encuentra nada si no coincide' do
    expect(described_class.new(portal).search('como timbro una factura').map(&:article)).to eq([billing])
    expect(described_class.new(portal).search('fatura timbrar').map(&:article)).to eq([billing])
    expect(described_class.new(portal).search('cambiar idioma teclado')).to be_empty
  end

  it 'no busca en artículos de otro portal ni en borradores' do
    create(:article, portal: create(:portal, slug: 'otro', account: account), account: account, author: agent,
                     title: 'Facturación en otro portal', content: 'Timbrar facturas.')
    create(:article, portal: portal, account: account, author: agent, title: 'Factura borrador', content: 'Timbrar.', status: :draft)
    expect(described_class.new(portal).search('timbrar factura').map(&:article)).to eq([billing])
  end

  it 'las soluciones aprobadas suman para encontrar el artículo' do
    words = 'quokka xilofono zarzamora'
    expect(described_class.new(portal).search(words)).to be_empty
    billing.portal_comments.create!(portal: portal, body: "El #{words} se arregla así", author_name: 'Ana', author_email: 'a@x.com',
                                    status: 'approved', solution: true)
    hit = described_class.new(portal).search(words).first
    expect(hit.article).to eq(billing)
    expect(hit.solutions.first[:text]).to include('quokka')
  end

  it 'el artículo abierto va primero aunque la pregunta no lo mencione' do
    agenda = create(:article, portal: portal, account: account, author: agent, title: 'Agenda', content: 'Cómo agendar.')
    expect(described_class.new(portal).search('¿y esto dónde lo encuentro?', prefer: agenda).map(&:article)).to eq([agenda])
    expect(described_class.new(portal).search('timbrar factura', prefer: agenda).map(&:article)).to eq([agenda, billing])
  end
end
