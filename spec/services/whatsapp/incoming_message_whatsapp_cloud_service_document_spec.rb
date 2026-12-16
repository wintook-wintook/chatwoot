require 'rails_helper'

# 2026-12-16: Meta manda el documento con «Content-Disposition: attachment;filename=lista.xlsx;filename*=»; el nombre
# quedaba «lista.xlsx;filename*=», las reglas de archivos leían la extensión «xlsx-filename*=» y el documento no se
# guardaba («Archivo no guardado por seguridad»).
describe Whatsapp::IncomingMessageWhatsappCloudService do
  let!(:whatsapp_channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:media_id) { 'doc-1234' }
  let(:xlsx_type) { 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }
  let(:document) { { id: media_id, mime_type: xlsx_type, filename: 'Lista de precios.xlsx' } }
  let(:params) do
    {
      phone_number: whatsapp_channel.phone_number, object: 'whatsapp_business_account',
      entry: [{ changes: [{ value: {
        contacts: [{ profile: { name: 'Cliente' }, wa_id: '5215511112222' }],
        messages: [{ from: '5215511112222', document: document, timestamp: '1664799904', type: 'document' }]
      } }] }]
    }.with_indifferent_access
  end
  let(:xlsx_bytes) { File.binread('spec/assets/sample.xlsx') }

  before do
    stub_request(:get, whatsapp_channel.media_url(media_id)).to_return(
      status: 200, headers: { 'content-type' => 'application/json' },
      body: { url: 'https://lookaside.local/doc', mime_type: document[:mime_type], id: media_id }.to_json
    )
    stub_request(:get, 'https://lookaside.local/doc').to_return(
      status: 200, body: xlsx_bytes,
      headers: { 'Content-Type' => document[:mime_type], 'Content-Disposition' => 'attachment;filename=Lista_de_precios.xlsx;filename*=' }
    )
  end

  def attachment
    whatsapp_channel.inbox.messages.last.attachments.first
  end

  it 'guarda el Excel con el nombre que trae el aviso de Meta' do
    described_class.new(inbox: whatsapp_channel.inbox, params: params).perform

    expect(attachment.file_type).to eq('file')
    expect(attachment.file).to be_attached
    expect(attachment.file.filename.to_s).to eq('Lista de precios.xlsx')
  end

  context 'when el aviso no trae nombre' do
    let(:document) { { id: media_id, mime_type: xlsx_type } }

    it 'usa el de la descarga sin lo que va después del punto y coma' do
      described_class.new(inbox: whatsapp_channel.inbox, params: params).perform

      expect(attachment.file).to be_attached
      expect(attachment.file.filename.to_s).to eq('Lista_de_precios.xlsx')
    end
  end

  context 'when el nombre del aviso no tiene extensión' do
    let(:document) { { id: media_id, mime_type: xlsx_type, filename: 'Lista' } }

    it 'prefiere el de la descarga, que sí la trae' do
      described_class.new(inbox: whatsapp_channel.inbox, params: params).perform

      expect(attachment.file).to be_attached
      expect(attachment.file.filename.to_s).to eq('Lista_de_precios.xlsx')
    end
  end

  context 'when de verdad no se puede guardar' do
    let(:document) { { id: media_id, mime_type: 'application/x-msdownload', filename: 'virus.exe' } }

    it 'deja el aviso en el idioma de la cuenta' do
      whatsapp_channel.inbox.account.update!(locale: 'es')
      described_class.new(inbox: whatsapp_channel.inbox, params: params).perform

      expect(attachment.file_type).to eq('fallback')
      expect(attachment.fallback_title).to eq('Archivo no guardado por seguridad (.exe)')
    end
  end
end
