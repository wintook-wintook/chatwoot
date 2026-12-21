require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F2: HTML de Discourse → markdown de artículo.
RSpec.describe PortalForum::ArticleContent do
  let(:forum) { 'https://foro.ejemplo.com' }
  let(:links) { { 735 => '/hc/ayuda-dali/articles/foro-735-consideraciones' } }
  let(:slugs) { { 735 => 'consideraciones' } }
  let(:link_for) { ->(id, slug) { links[id] if slug.nil? || slug == slugs[id] } }
  let(:image_for) { ->(url) { "https://sistema/copias/#{File.basename(url)}" if url.include?('/uploads/') } }

  def convert(html) = described_class.new(html, forum_url: forum, link_for: link_for, image_for: image_for)

  it 'de la imagen en «lightbox» deja solo la ORIGINAL, copiada, sin el nombre ni el tamaño que pinta el foro' do
    html = <<~HTML
      <p><div class="lightbox-wrapper"><a class="lightbox" href="//foro.ejemplo.com/uploads/default/original/1X/abc.jpeg">
      <img src="//foro.ejemplo.com/uploads/default/optimized/1X/abc_2_690x347.jpeg" alt="Pantalla de contactos">
      <div class="meta"><svg class="fa"><use href="#far-image"></use></svg><span class="filename">image</span>
      <span class="informations">1000×500 50 KB</span></div></a></div></p>
    HTML
    content = convert(html)
    expect(content.markdown).to eq('![Pantalla de contactos](https://sistema/copias/abc.jpeg)')
    expect(content.image_urls).to eq(['https://foro.ejemplo.com/uploads/default/original/1X/abc.jpeg'])
  end

  it 'deja la imagen del foro si no se pudo copiar y no toca imágenes de otros sitios; quita los emojis en imagen' do
    html = '<p>Listo <img class="emoji" src="/images/emoji/check.png" alt=":check:"> ' \
           '<img src="https://otro.sitio/logo.png" alt="logo"></p>'
    expect(convert(html).markdown).to eq('Listo ![logo](https://otro.sitio/logo.png)')

    no_copy = described_class.new('<img src="/uploads/default/original/x.png" alt="x">', forum_url: forum)
    expect(no_copy.markdown).to eq('![x](https://foro.ejemplo.com/uploads/default/original/x.png)')
  end

  it 'liga los temas importados, también desde el dominio anterior si es el mismo tema; los demás quedan al foro' do
    html = <<~HTML
      <p>Lee <a href="https://foro.ejemplo.com/t/consideraciones/735">Antes</a> y
      <a href="https://foro.viejo.com/t/consideraciones/735#paso-2">Paso 2</a>, no
      <a href="https://otro-foro.com/t/otra-cosa/735">Ajeno</a> ni
      <a href="/t/no-importado/999">Otro</a>.</p>
    HTML
    expect(convert(html).markdown).to eq(
      'Lee [Antes](/hc/ayuda-dali/articles/foro-735-consideraciones) y [Paso 2](/hc/ayuda-dali/articles/foro-735-consideraciones), ' \
      'no [Ajeno](https://otro-foro.com/t/otra-cosa/735) ni [Otro](https://foro.ejemplo.com/t/no-importado/999).'
    )
  end

  it 'quita las anclas de los títulos y las menciones quedan como texto' do
    html = '<h2><a name="paso-1" class="anchor" href="#paso-1"></a>Paso 1</h2><p>Pregúntale a <a class="mention" href="/u/ana">@ana</a></p>'
    expect(convert(html).markdown).to eq("## Paso 1\n\nPregúntale a @ana")
  end

  it 'videos y tarjetas de otros sitios quedan como liga; citas y «details» se conservan' do
    html = <<~HTML
      <div class="lazy-video-container" data-video-id="abc123" data-video-title="Cómo conectar" data-provider-name="youtube"></div>
      <aside class="onebox" data-onebox-src="https://meta.com/ayuda"><article class="onebox-body"><h3><a href="https://meta.com/ayuda">Ayuda de Meta</a></h3></article></aside>
      <aside class="quote"><div class="title">ana dijo:</div><blockquote><p>Primero verifica</p></blockquote></aside>
      <details><summary>Ver requisitos</summary><p>Página activa</p></details>
    HTML
    markdown = convert(html).markdown
    expect(markdown).to include('[Cómo conectar](https://www.youtube.com/watch?v=abc123)', '[Ayuda de Meta](https://meta.com/ayuda)',
                                '> Primero verifica', '**Ver requisitos**', 'Página activa')
    expect(markdown).not_to include('ana dijo')
  end

  it 'conserva las tablas' do
    html = '<div class="md-table"><table><thead><tr><th>Trámite</th><th>Tiempo</th></tr></thead>' \
           '<tbody><tr><td>Verificar</td><td>2 días</td></tr></tbody></table></div>'
    expect(convert(html).markdown).to include('| Trámite | Tiempo |', '| Verificar | 2 días |')
  end

  it 'respeta los saltos de línea del foro y el renglón siguiente no empieza con espacio' do
    expect(convert("<p><strong>Introducción</strong><br>\nUn acceso externo<br>\npermite colaborar</p>").markdown)
      .to eq("**Introducción**\\\nUn acceso externo\\\npermite colaborar")
  end
end
