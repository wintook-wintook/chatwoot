require 'rails_helper'

# Los códigos entre corchetes de las guías son para Dali; quien lee el Centro de ayuda los veía tal cual (31/12/2026).
RSpec.describe PortalCommunity::GuideMarks do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:portal) do
    create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug, custom_domain: 'www.example.com',
                    config: { allowed_locales: %w[es], default_locale: 'es' })
  end
  let(:marks) { described_class.new(portal) }

  def guide(key, title, content = 'Texto')
    create(:article, account: account, portal: portal, author: admin, title: title, slug: "kontrolya-#{key.dasherize}", content: content,
                     status: :published, category: nil, meta: { 'guide_key' => key })
  end

  it 'la pantalla que ya se nombró se quita con su paréntesis; si no se nombró, sale con su nombre' do
    expect(marks.call('Ajustes › Bandejas de Entrada ([[inboxes]]) › «Añadir»')).to eq('Ajustes › Bandejas de Entrada › «Añadir»')
    expect(marks.call('Abre [[inboxes]].')).to eq('Abre Ajustes › Bandejas de entrada.')
    expect(marks.call('Bandejas de Entrada ([[inboxes]], solo admin)')).to eq('Bandejas de Entrada (solo admin)')
  end

  it 'otra guía es una liga a su artículo; sin ligas, su título' do
    guide('cotizaciones', 'Cotizaciones')
    text = 'Detalle en la guía [[cotizaciones]].'
    expect(marks.call(text)).to eq("Detalle en la guía [Cotizaciones](/hc/#{portal.slug}/articles/kontrolya-cotizaciones).")
    expect(marks.call(text, plain: true)).to eq('Detalle en la guía Cotizaciones.')
    expect(marks.call('Ver [[guia_borrada]]')).to eq('Ver Guia borrada')
  end

  it '«agenda» es guía y pantalla: es la guía solo si lo dice' do
    guide('agenda', 'Tu agenda')
    expect(marks.call('ver la guía [[agenda]]', plain: true)).to eq('ver la guía Tu agenda')
    expect(marks.call('abre [[agenda]]', plain: true)).to eq("abre #{Assistant::Pages.label('agenda')}")
  end

  it 'ninguna guía real se queda con códigos, huecos ni signos sueltos' do
    texts = Assistant::Guides.load_files.map { |each| [each.body, marks.call(each.body)] }
    expect(texts.map(&:last).grep(/\[\[|\]\]/)).to be_empty
    texts.each { |before, after| expect(after.scan(/\(\s*\)|\([;,]|[;,]\)/).size).to be <= before.scan(/\(\s*\)|\([;,]|[;,]\)/).size }
  end

  describe 'en el Centro de ayuda', type: :request do
    let!(:article) { guide('correo', 'Correo', 'Ajustes › Bandejas de Entrada ([[inboxes]]) › Email') }

    include PortalHelper

    # La página completa no abre en pruebas (falta portal.js compilado): se prueba lo que pinta.
    it 'la página y el buscador no los enseñan, y lo guardado no cambia' do
      expect(article_text(article)).to eq('Ajustes › Bandejas de Entrada › Email')
      get "/hc/#{portal.slug}/es/articles.json", params: { query: 'Correo' }
      expect(response.parsed_body['payload'].pluck('content')).to eq(['Ajustes › Bandejas de Entrada › Email'])
      expect(article.reload.content).to include('[[inboxes]]')
    end

    it 'un artículo de otro Centro de ayuda queda como lo escribieron' do
      other = create(:portal, account: account)
      own = create(:article, account: account, portal: other, author: admin, content: 'usa [[inboxes]]', status: :published, category: nil)
      expect(article_text(own)).to eq('usa [[inboxes]]')
    end
  end
end
