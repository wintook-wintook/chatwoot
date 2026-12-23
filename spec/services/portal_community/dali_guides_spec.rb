require 'rails_helper'

# docs/preguntas_de_mi_cuenta_plan.md F1d: en la prueba real el modelo inventaba el dominio de las ligas a las guías.
RSpec.describe PortalCommunity::DaliGuides do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, slug: 'ayuda-dali', account: account, config: { allowed_locales: %w[es] }) }
  let(:article) do
    create(:article, portal: portal, account: account, author: create(:user, account: account), title: 'Mi perfil',
                     slug: 'kontrolya-mi-perfil', content: 'Para cambiar tu contraseña ve a Configuración de Perfil.')
  end
  let(:guides) { described_class.new(portal) }
  let(:url) { '/hc/ayuda-dali/articles/kontrolya-mi-perfil' }

  before do
    hit = PortalCommunity::ArticleSearch::Hit.new(article: article, solutions: [])
    allow(PortalCommunity::ArticleSearch).to receive(:new).and_return(instance_double(PortalCommunity::ArticleSearch, search: [hit]))
    guides.search('contraseña')
  end

  it '[guía: ID] se vuelve la liga de siempre y cuenta como fuente' do
    content = I18n.with_locale(:es) { guides.with_links("Ve a Configuración de Perfil. [guía: #{article.id}]") }
    expect(content).to end_with("Más detalle en el artículo: [Mi perfil](#{url})")
    expect(guides.cited(content)).to eq([article.id])
  end

  it 'una liga a la guía con un dominio inventado queda con la suya (sin repetir «Más detalle»)' do
    %w[https://ayuda-dali/articles/kontrolya-mi-perfil https://hc/ayuda-dali/articles/kontrolya-mi-perfil
       https://www.kontrolya.com/hc/ayuda-dali/articles/kontrolya-mi-perfil].each do |wrong|
      content = guides.with_links("Aquí tienes la [guía completa](#{wrong}). [guía: #{article.id}]")
      expect(content).to eq("Aquí tienes la [guía completa](#{url}).")
      expect(guides.cited(content)).to eq([article.id])
    end
  end

  it 'una marca a media oración se vuelve la liga ahí mismo (F1d: «consulta la guía .»)' do
    content = guides.with_links("Para más detalles, consulta la guía [guía: #{article.id}].\n¿Algo más?")
    expect(content).to eq("Para más detalles, consulta la guía [Mi perfil](#{url}).\n¿Algo más?")
    expect(guides.cited(content)).to eq([article.id])
  end

  it 'una marca con otras palabras adentro también se vuelve la liga; una liga «[Guía 3](…)» no es marca' do
    content = guides.with_links("Consulta la guía completa [aquí: guía #{article.id}].")
    expect(content).to eq("Consulta la guía completa [Mi perfil](#{url}).")
    expect(guides.with_links("Consulta la guía [aquí: #{article.id}].")).to eq("Consulta la guía [Mi perfil](#{url}).")
    expect(guides.with_links('Horario [cierre: 999999].')).to eq('Horario [cierre: 999999].')
    expect(guides.with_links('Mira [Guía 3](https://example.com/3).')).to eq('Mira [Guía 3](https://example.com/3).')
  end

  it 'una guía que no trajo la búsqueda no se liga; otras ligas no se tocan' do
    content = guides.with_links('Mira [esto](https://example.com/x). [guía: 999999]')
    expect(content).to eq('Mira [esto](https://example.com/x).')
    expect(guides.cited(content)).to eq([])
  end
end
