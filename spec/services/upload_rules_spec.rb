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

  # Tope de conversaciones por cuenta (Súper Administrador, 2026-12-16) y el de cada canal.
  describe 'tope por cuenta y por canal' do
    let(:account) { create(:account) }

    def chat(name, type, megas, **opts)
      I18n.with_locale(:es) do
        described_class.error_for(name: name, content_type: type, size: megas.megabytes, context: :chat, account: account, **opts)
      end
    end

    it 'sin nada son 16 MB; el Súper Administrador lo sube hasta 100 y lo de fuera de rango se acota' do
      expect(described_class.chat_max_mb(account)).to eq(16)
      account.update!(limits: { 'chat_file_mb' => 50 })
      expect(described_class.chat_max_mb(account)).to eq(50)
      expect(chat('a.pdf', 'application/pdf', 40)).to be_nil
      expect(chat('a.pdf', 'application/pdf', 51)).to include('50 MB')
      account.update!(limits: { 'chat_file_mb' => 500 })
      expect(described_class.chat_max_mb(account)).to eq(100)
    end

    it 'el canal manda si acepta menos: WhatsApp documentos 100, videos 16, imágenes 5; correo 25' do
      account.update!(limits: { 'chat_file_mb' => 50 })
      expect(chat('a.pdf', 'application/pdf', 40, channel: 'whatsapp')).to be_nil
      expect(chat('v.mp4', 'video/mp4', 20, channel: 'whatsapp')).to include('WhatsApp', 'videos', '16 MB')
      expect(chat('f.png', 'image/png', 6, channel: 'whatsapp')).to include('imágenes', '5 MB')
      expect(chat('a.pdf', 'application/pdf', 30, channel: 'email')).to include('correo', '25 MB')
      expect(chat('a.pdf', 'application/pdf', 30)).to be_nil # web o interna: solo el de la cuenta
    end
  end
end
