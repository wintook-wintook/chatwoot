# frozen_string_literal: true

require 'rails_helper'

# Reglas de archivos (2026-12-11): lista de permitidos, contenido real y tamaño por contexto.
RSpec.describe UploadRules do
  def io(bytes, name, type = 'application/octet-stream')
    Rack::Test::UploadedFile.new(StringIO.new(bytes), type, original_filename: name)
  end

  it 'acepta documentos e imágenes y rechaza programas, comprimidos, páginas y macros' do
    expect(described_class.error_for_io(io("%PDF-1.4\n%hola\n", 'cotizacion.pdf'), :document)).to be_nil
    expect(described_class.error_for_io(io("\x89PNG\r\n\x1a\n#{"\x00" * 20}", 'foto.png'), :document)).to be_nil
    %w[setup.exe script.js nota.html dibujo.svg todo.zip macro.docm app.apk].each do |name|
      expect(described_class.error_for_io(io('hola', name), :document)).to be_present, name
    end
  end

  it 'revisa el contenido: un programa renombrado a .pdf no entra' do
    exe = io("MZ\x90\x00#{"\x00" * 200}This program cannot be run in DOS mode", 'factura.pdf', 'application/pdf')
    expect(described_class.error_for_io(exe, :document)).to include('por dentro', 'pdf').or include('content')
  end

  it 'cada contexto tiene su tope y sus tipos: audio solo en conversaciones' do
    expect(described_class.error_for(name: 'a.pdf', content_type: 'application/pdf', size: 11.megabytes, context: :document)).to be_present
    expect(described_class.error_for(name: 'a.pdf', content_type: 'application/pdf', size: 11.megabytes, context: :chat)).to be_nil
    expect(described_class.error_for(name: 'a.pdf', content_type: 'application/pdf', size: 17.megabytes, context: :chat)).to be_present
    expect(described_class.error_for(name: 'nota.ogg', content_type: 'audio/ogg', size: 100, context: :chat)).to be_nil
    expect(described_class.error_for(name: 'nota.ogg', content_type: 'audio/ogg', size: 100, context: :document)).to be_present
    expect(described_class.error_for(name: 'x.docx', content_type: 'application/zip', size: 100, context: :document)).to be_nil
  end
end
