require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F2 (D6): copiar al sistema las imágenes del foro.
RSpec.describe PortalForum::ImageCopier do
  let(:forum) { 'https://foro.ejemplo.com' }
  let(:image) { "#{forum}/uploads/default/original/1X/abc.png" }
  let(:png) { Rails.root.join('spec/assets/avatar.png').read }
  let(:copier) { described_class.new(forum, pause: 0) }

  it 'copia la imagen del foro, regresa la dirección de la copia y la recuerda' do
    stub = stub_request(:get, image).to_return(status: 200, body: png, headers: { 'Content-Type' => 'image/png' })

    copy = copier.call(image)
    expect(copy).to include('/rails/active_storage/blobs/')
    blob = ActiveStorage::Blob.last
    expect([blob.filename.to_s, blob.content_type]).to eq(['abc.png', 'image/png'])
    expect(copier.call(image)).to eq(copy)
    expect(stub).to have_been_requested.once
    expect(copier.known).to eq(image => copy)
  end

  it 'no vuelve a bajar las que el artículo ya tenía copiadas' do
    known = described_class.new(forum, known: { image => 'https://sistema/copia.png' }, pause: 0)
    expect(known.call(image)).to eq('https://sistema/copia.png')
  end

  it 'sigue una redirección https (almacenamiento del foro)' do
    stub_request(:get, image).to_return(status: 302, headers: { 'Location' => 'https://cdn.ejemplo.com/abc.png' })
    stub_request(:get, 'https://cdn.ejemplo.com/abc.png').to_return(status: 200, body: png, headers: { 'Content-Type' => 'image/png' })
    expect(copier.call(image)).to include('/rails/active_storage/blobs/')
  end

  it 'no baja nada de otros sitios ni fuera de /uploads/' do
    expect(copier.call('https://otro.sitio/uploads/x.png')).to be_nil
    expect(copier.call("#{forum}/u/ana/avatar.png")).to be_nil
    expect(copier.failed).to be_empty
  end

  it 'si no es imagen, pesa de más o falla, deja la del foro y lo anota' do
    stub_request(:get, image).to_return(status: 200, body: '<html>', headers: { 'Content-Type' => 'text/html' })
    expect(copier.call(image)).to be_nil

    big = "#{forum}/uploads/default/original/1X/big.png"
    stub_const('PortalForum::ImageCopier::MAX_BYTES', 10)
    stub_request(:get, big).to_return(status: 200, body: png, headers: { 'Content-Type' => 'image/png' })
    expect(copier.call(big)).to be_nil

    gone = "#{forum}/uploads/default/original/1X/gone.png"
    stub_request(:get, gone).to_return(status: 404)
    expect(copier.call(gone)).to be_nil
    expect(copier.failed).to eq([image, big, gone])
  end
end
