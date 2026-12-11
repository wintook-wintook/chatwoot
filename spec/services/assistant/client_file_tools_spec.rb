# frozen_string_literal: true

require 'rails_helper'

# Dali — expediente del cliente: «¿qué archivos mandó Acme?» y «mándale el contrato».
RSpec.describe Assistant::ClientFileTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:admin) { Access::Grant.new(nil, nil) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:org) { account.organizations.create!(name: 'Acme') }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez', organization: org) }
  let(:pdf) { Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.pdf'), 'application/pdf') }
  let!(:contract) { local_file(contact, ClientFiles::Categories.for(account).find_by(name: 'Contrato')) }

  # Un archivo que está en nuestro servidor (lo de conversaciones y campo; lo subido a mano va a Drive desde 2026-12-11).
  def local_file(owner, category = nil)
    blob = ActiveStorage::Blob.create_and_upload!(io: Rails.root.join('spec/assets/sample.pdf').open, filename: 'sample.pdf',
                                                  content_type: 'application/pdf')
    ClientFile.create!(account: account, contact: owner, organization: owner.organization, source: 'upload', user: user, blob: blob,
                       name: 'sample.pdf', category: category, occurred_at: Time.current)
  end

  def open_conversation
    conversation = create(:conversation, account: account, contact: contact)
    create(:inbox_member, user: user, inbox: conversation.inbox)
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :incoming, sender: contact)
    conversation
  end

  it 'lista los archivos de la organización, por categoría y por nombre' do
    found = tools.call('client_files', { 'organization_id' => org.id, 'category' => 'contra' })[:result]
    expect(found[:files].sole).to include(id: contract.id, name: 'sample.pdf', category: 'Contrato', sent_by: 'nosotros (el equipo)')
    expect(tools.call('client_files', { 'contact_id' => contact.id, 'query' => 'factura' })[:result][:total]).to eq(0)
    expect(tools.call('client_files', {})[:result][:error]).to include('de qué cliente')
  end

  it 'propone mandarlo por su conversación y al confirmar sale con el archivo y queda visible al cliente' do
    conversation = open_conversation
    proposal = tools.call('propose_send_client_file', { 'file_id' => contract.id })[:proposal]
    expect(proposal['labels']['rows']).to include(%w[FILE sample.pdf], ['CLIENT', 'Mario Pérez'])

    executor.call('send_client_file', proposal['payload'])
    message = conversation.messages.outgoing.last
    expect(message.attachments.sole.file.blob_id).to eq(contract.blob_id)
    expect(contract.reload.visible_to_client).to be(true)
  end

  it 'solo del cliente que dijo el usuario: un id inventado no pasa, ni al listar ni al mandar' do
    jane = create(:contact, account: account, name: 'Jane Roe')
    tools.turn = { question: 'mándale a Mario el contrato', said: 'mándale a mario el contrato' }
    expect(tools.call('client_files', { 'contact_id' => jane.id })[:result][:error]).to include('con qué cliente')
    expect(tools.call('client_files', { 'contact_id' => contact.id })[:result][:files].size).to eq(1)

    other = local_file(jane)
    expect(tools.call('propose_send_client_file', { 'file_id' => other.id })[:result][:error]).to include('con qué cliente')

    tools.turn = { question: '¿qué archivos tiene acme?', said: '¿qué archivos tiene acme?' }
    expect(tools.call('client_files', { 'organization_id' => org.id })[:result][:total]).to eq(1)
    other_org = account.organizations.create!(name: 'Zeta')
    expect(tools.call('client_files', { 'organization_id' => other_org.id })[:result][:error]).to include('de qué cliente')
  end

  it 'de Drive lo baja y lo adjunta (el cliente no tiene acceso a ese Drive); de una liga, manda la liga' do
    conversation = open_conversation
    DriveConnection.create!(account: account, google_email: 'a@empresa.com',
                            tokens: { 'access_token' => 't', 'expires_at' => 1.day.from_now.iso8601 })
    sheet = ClientFile.create!(account: account, contact: contact, source: 'link', storage: 'drive', external_id: 'd1',
                               external_url: 'https://docs.google.com/spreadsheets/d/d1/edit', name: 'Inventario',
                               mime_type: 'application/vnd.google-apps.spreadsheet', user: user, occurred_at: Time.current)
    stub_request(:get, %r{drive/v3/files/d1/export}).to_return(status: 200, body: 'PK hoja')
    executor.call('send_client_file', tools.call('propose_send_client_file', { 'file_id' => sheet.id })[:proposal]['payload'])
    expect(conversation.messages.outgoing.last.attachments.sole.file.filename.to_s).to eq('Inventario.xlsx')

    page = ClientFile.create!(account: account, contact: contact, source: 'link', storage: 'link', external_url: 'https://acme.com/manual',
                              name: 'Manual', user: user, occurred_at: Time.current)
    executor.call('send_client_file', tools.call('propose_send_client_file', { 'file_id' => page.id })[:proposal]['payload'])
    expect(conversation.messages.outgoing.last.content).to include('https://acme.com/manual')
  end

  it 'agrega una liga al expediente del cliente que dijo el usuario' do
    tools.turn = { question: 'agrega al expediente de Mario esta hoja https://docs.google.com/spreadsheets/d/x/edit',
                   said: 'agrega al expediente de mario esta hoja https://docs.google.com/spreadsheets/d/x/edit' }
    proposal = tools.call('propose_add_client_link', { 'contact_id' => contact.id, 'url' => 'https://docs.google.com/spreadsheets/d/x/edit',
                                                       'name' => 'Inventario', 'category' => 'contrato' })[:proposal]
    expect(proposal['labels']['rows']).to include(%w[NAME Inventario], ['CLIENT', 'Mario Pérez'], %w[TYPE Contrato])
    executor.call('add_client_link', proposal['payload'])
    expect(account.client_files.find_by(source: 'link')).to have_attributes(storage: 'drive', contact_id: contact.id, name: 'Inventario')

    jane = create(:contact, account: account, name: 'Jane Roe')
    error = tools.call('propose_add_client_link', { 'contact_id' => jane.id, 'url' => 'https://x.com' })[:result][:error]
    expect(error).to include('con qué cliente')
  end

  it 'crea una hoja de cálculo vacía en la carpeta del cliente en Drive y la deja en su expediente' do
    tools.turn = { question: 'créale a Mario una hoja de cálculo de inventario', said: 'creale a mario una hoja de calculo de inventario' }
    expect(tools.call('propose_create_client_doc', { 'contact_id' => contact.id, 'kind' => 'spreadsheet' })[:result][:error])
      .to include('Google Drive')

    DriveConnection.create!(account: account, google_email: 'a@empresa.com',
                            tokens: { 'access_token' => 't', 'expires_at' => 1.day.from_now.iso8601 })
    sheet = { id: 's1', name: 'Inventario', mimeType: 'application/vnd.google-apps.spreadsheet',
              webViewLink: 'https://docs.google.com/spreadsheets/d/s1/edit' }
    created = stub_request(:post, %r{drive/v3/files\?}).with { |r| r.body.include?('google-apps.spreadsheet') }
                                                       .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: sheet.to_json)
    stub_request(:post, %r{drive/v3/files\?}).with { |r| r.body.include?('google-apps.folder') }
                                             .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: { id: 'f1' }.to_json)

    proposal = tools.call('propose_create_client_doc', { 'contact_id' => contact.id, 'kind' => 'spreadsheet', 'name' => 'Inventario' })[:proposal]
    expect(proposal['labels']['rows']).to include(%w[NAME Inventario], ['DOC_KIND', I18n.t('client_files.kinds.spreadsheet')])
    result = executor.call('create_client_doc', proposal['payload'])
    expect(created).to have_been_requested
    expect(result['path']).to eq('https://docs.google.com/spreadsheets/d/s1/edit')
    expect(account.client_files.find_by(external_id: 's1')).to have_attributes(storage: 'drive', contact_id: contact.id, name: 'Inventario')
  end

  it 'sin conversación con el cliente lo dice' do
    result = tools.call('propose_send_client_file', { 'file_id' => contract.id })
    expect(result[:result][:error]).to include('no tiene una conversación')
  end
end
