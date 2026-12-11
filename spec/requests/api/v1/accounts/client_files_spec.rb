# frozen_string_literal: true

require 'rails_helper'

# Expediente del cliente — pestaña «Archivos» (caso, organización y contacto), «Guardar en el expediente» y portal.
RSpec.describe 'Client files API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:org) { Organization.create!(account: account, name: 'Acme') }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez', organization: org) }
  let(:other) { create(:contact, account: account, name: 'Ana Ruiz', organization: org) }
  let(:ticket) { CaseTicket.create!(account: account, title: 'Falla', contact: contact, organization: org) }
  let(:url) { "/api/v1/accounts/#{account.id}/client_files" }
  let(:pdf) { Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.pdf'), 'application/pdf') }
  let(:drive_files) { 'https://www.googleapis.com/drive/v3/files' }

  # 2026-12-11: lo que se sube a mano va al Google Drive de la empresa (aquí, Google de mentiras).
  before do
    DriveConnection.create!(account: account, google_email: 'archivo@empresa.com',
                            tokens: { 'access_token' => 'tok', 'refresh_token' => 'ref', 'expires_at' => 1.day.from_now.iso8601 })
    stub_request(:post, /#{Regexp.escape(drive_files)}\?/)
      .to_return { { status: 200, headers: json, body: { id: "carpeta#{SecureRandom.hex(2)}" }.to_json } }
    stub_request(:post, %r{\Ahttps://www.googleapis.com/upload/drive/v3/files}).to_return do
      id = "f#{SecureRandom.hex(3)}"
      { status: 200, headers: json, body: { id: id, name: 'sample.pdf', mimeType: 'application/pdf', size: '433',
                                            webViewLink: "https://drive.google.com/file/d/#{id}/view" }.to_json }
    end
  end

  def json = { 'Content-Type' => 'application/json' }

  def upload(params, user = admin)
    post url, params: { file: pdf }.merge(params), headers: user.create_new_auth_token
    response.parsed_body['file']
  end

  def list(params, user = admin)
    get url, params: params, headers: user.create_new_auth_token, as: :json
    response.parsed_body
  end

  def seller_of(user)
    role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: user).update!(access_role: role)
    user
  end

  it 'sube al caso y se ve en el caso, el contacto y la organización, con las categorías de base' do
    file = upload(case_ticket_id: ticket.id, visible_to_client: true)
    expect(file).to include('source' => 'upload', 'direction' => 'team', 'visible_to_client' => true, 'can_delete' => true)
    expect(file['case']).to include('folio' => ticket.folio)

    body = list(organization_id: org.id)
    expect(body['files'].pluck('id')).to eq([file['id']])
    expect(body['categories'].pluck('name')).to include('Contrato', 'Factura')
    expect(body['cases'].pluck('id')).to eq([ticket.id])
    expect(list(contact_id: contact.id)['total']).to eq(1)
    expect(list(contact_id: other.id)['total']).to eq(0)
  end

  it 'lo subido va al Drive de la empresa, en su carpeta, y en nuestro servidor no queda nada' do
    blobs = ActiveStorage::Blob.count
    file = upload(case_ticket_id: ticket.id)
    expect(file).to include('storage' => 'drive', 'content_type' => 'application/pdf')
    expect(file['url']).to start_with('https://drive.google.com/file/d/')
    expect(ActiveStorage::Blob.count).to eq(blobs)
    expect(account.drive_connection.reload.folders.keys).to contain_exactly('root', "org:#{org.id}", "case:#{ticket.id}")
  end

  it '«Nuevo»: crea una hoja de cálculo vacía en la carpeta del caso y la deja en el expediente' do
    created = { id: 's1', name: 'Inventario', mimeType: 'application/vnd.google-apps.spreadsheet',
                webViewLink: 'https://docs.google.com/spreadsheets/d/s1/edit' }
    sheet = stub_request(:post, /#{Regexp.escape(drive_files)}\?/).with { |r| r.body.include?('google-apps.spreadsheet') }
                                                                  .to_return(status: 200, headers: json, body: created.to_json)
    post "#{url}/link", params: { case_ticket_id: ticket.id, new_kind: 'spreadsheet', name: 'Inventario' },
                        headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    expect(sheet).to have_been_requested
    expect(response.parsed_body['file']).to include('storage' => 'drive', 'name' => 'Inventario',
                                                    'url' => 'https://docs.google.com/spreadsheets/d/s1/edit')
    expect(account.drive_connection.reload.folders.keys).to include("case:#{ticket.id}")

    post "#{url}/link", params: { case_ticket_id: ticket.id, new_kind: 'exe' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'clasifica, mueve a otro caso del cliente y filtra por categoría' do
    file = upload(organization_id: org.id)
    category = ClientFiles::Categories.for(account).find_by(name: 'Factura')
    patch "#{url}/#{file['id']}", params: { category_id: category.id, case_ticket_id: ticket.id }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['file']).to include('category' => { 'id' => category.id, 'name' => 'Factura' })
    expect(list(case_ticket_id: ticket.id)['total']).to eq(1)
    expect(list(organization_id: org.id, category_id: 'none')['total']).to eq(0)

    stranger = CaseTicket.create!(account: account, title: 'Ajeno', contact: create(:contact, account: account))
    patch "#{url}/#{file['id']}", params: { case_ticket_id: stranger.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'lo que no se subió aquí se quita del expediente (no se borra); lo subido, solo quien lo subió o el Administrador' do
    conversation = create(:conversation, account: account, contact: contact)
    message = create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :incoming, sender: contact)
    attachment = message.attachments.new(account_id: account.id, file_type: :audio)
    attachment.file.attach(io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'nota.mp3', content_type: 'audio/mpeg')
    attachment.save!

    post "#{url}/from_message", params: { message_id: message.id }, headers: admin.create_new_auth_token, as: :json
    saved = response.parsed_body['files'].sole
    expect(saved).to include('source' => 'conversation', 'direction' => 'client', 'can_delete' => false)

    delete "#{url}/#{saved['id']}", headers: admin.create_new_auth_token
    expect(ClientFile.find(saved['id']).hidden_at).to be_present
    expect(attachment.reload.file).to be_attached
    expect(list(contact_id: contact.id)['total']).to eq(0)

    mine = upload(contact_id: contact.id)
    seller = seller_of(create(:user, account: account, role: :agent))
    delete "#{url}/#{mine['id']}", headers: seller.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
    delete "#{url}/#{mine['id']}", headers: admin.create_new_auth_token
    expect(ClientFile.exists?(mine['id'])).to be(false)
  end

  it 'sin Drive conectado no se sube (queda la liga); un .exe disfrazado de PDF se rechaza antes de mandarlo a Drive' do
    exe = Rack::Test::UploadedFile.new(StringIO.new("MZ\x90\x00#{"\x00" * 200}"), 'application/pdf', original_filename: 'factura.pdf')
    post url, params: { file: exe, contact_id: contact.id }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    expect(a_request(:post, %r{upload/drive})).not_to have_been_made

    account.drive_connection.destroy!
    expect(list(contact_id: contact.id)['drive']).to include('connected' => false)
    post url, params: { file: pdf, contact_id: contact.id }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Google Drive')

    post "#{url}/link", params: { contact_id: contact.id, url: 'https://docs.google.com/spreadsheets/d/abc/edit', name: 'Inventario' },
                        headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['file']).to include('source' => 'link', 'storage' => 'drive', 'name' => 'Inventario', 'can_delete' => true)
    post "#{url}/link", params: { contact_id: contact.id, url: 'javascript:alert(1)' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'con «solo lo suyo» ve los archivos de sus casos, no los de casos ajenos' do
    seller = seller_of(create(:user, account: account, role: :agent))
    type = CaseType.create!(account: account, name: 'Oportunidad', color: '#3b82f6', case_class: 'commercial')
    mine = CaseTicket.create!(account: account, title: 'Mía', contact: contact, case_type: type, assignee: seller)
    theirs = CaseTicket.create!(account: account, title: 'Ajena', contact: contact, case_type: type, assignee: admin)
    upload(case_ticket_id: mine.id)
    upload(case_ticket_id: theirs.id)

    expect(list({ contact_id: contact.id }, seller)['files'].map { |f| f['case']['id'] }).to eq([mine.id])
  end

  it 'el portal muestra lo que subió el cliente y lo compartido, no lo interno; y deja subir' do
    upload(organization_id: org.id, visible_to_client: true)
    upload(organization_id: org.id)
    link = ClientPortalLink.for!(account: account, organization: org)
    post "/cliente/#{link.token}/quien", params: { contact_id: contact.id }

    expect(ClientFiles::Portal.for(link).size).to eq(1)
    post "/cliente/#{link.token}/documentos", params: { file: pdf }
    expect(ClientFiles::Portal.for(link).map(&:direction)).to contain_exactly('client', 'team')
    mine = account.client_files.find_by(source: 'portal_upload')
    expect(mine).to have_attributes(sender_contact_id: contact.id, organization_id: org.id, storage: 'drive')

    # Él no tiene acceso al Drive de la empresa: se lo pasamos nosotros.
    stub_request(:get, %r{drive/v3/files/#{mine.external_id}\?alt=media}).to_return(status: 200, body: '%PDF-1.4 hola')
    get "/cliente/#{link.token}/documentos/#{mine.id}"
    expect(response.body).to eq('%PDF-1.4 hola')
    expect(response.headers['Content-Disposition']).to include('sample.pdf')
  end
end
