# frozen_string_literal: true

require 'rails_helper'

# Vencimientos del cliente (va con Obligaciones): e.firma y CSD con su .cer (la fecha, el RFC y el número se leen
# solos), avisos 60/30/7/0 días antes al responsable y 30/7/0 al cliente, y lo que ve en su portal.
RSpec.describe 'Client deadlines API' do
  let(:account) { create(:account, locale: 'es') }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:headers) { admin.create_new_auth_token }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Contadora') }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna', owner: admin) }

  before { create(:contact, account: account, name: 'Rosa Luna', organization_id: organization.id) }

  # Un .cer como los del SAT: RFC en x500UniqueIdentifier, número en ASCII dentro del serial; el CSD trae sucursal (OU).
  def sat_cer(expires_at, csd: false)
    key = OpenSSL::PKey::RSA.new(2048)
    parts = [['CN', 'ROSA LUNA'], ['x500UniqueIdentifier', 'LURR800101AB1 / LURR800101MDFNNS09']]
    parts << %w[OU Matriz] if csd
    name = OpenSSL::X509::Name.new(parts)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = OpenSSL::BN.new('3330303031303030303030353030303033343136', 16)
    cert.subject = name
    cert.issuer = name
    cert.public_key = key.public_key
    cert.not_before = 1.year.ago
    cert.not_after = expires_at
    cert.sign(key, OpenSSL::Digest.new('SHA256'))
    Rack::Test::UploadedFile.new(StringIO.new(cert.to_der), 'application/x-x509-ca-cert', original_filename: 'efirma.cer')
  end

  it 'con el .cer se llenan solos la fecha, el RFC, el número y el tipo; se renueva subiendo el nuevo' do
    post "#{base}/client_deadlines", params: { organization_id: organization.id, certificate: sat_cer(Time.zone.local(2027, 3, 15, 12)) },
                                     headers: headers
    expect(response).to have_http_status(:ok)
    body = response.parsed_body['deadline']
    expect(body.values_at('kind', 'expires_on', 'rfc', 'serial')).to eq(%w[efirma 2027-03-15 LURR800101AB1 30001000000500003416])
    expect(body.dig('certificate', 'name')).to eq('efirma.cer')

    deadline = ClientDeadline.find(body['id'])
    deadline.update_columns(notified_days: 30) # rubocop:disable Rails/SkipsModelValidations
    patch "#{base}/client_deadlines/#{deadline.id}", params: { certificate: sat_cer(Time.zone.local(2031, 3, 15, 12)) }, headers: headers
    expect(deadline.reload.expires_on).to eq(Date.new(2031, 3, 15))
    expect(deadline.notified_days).to be_nil

    post "#{base}/client_deadlines", params: { organization_id: organization.id, certificate: sat_cer(1.year.from_now, csd: true) },
                                     headers: headers
    expect(response.parsed_body.dig('deadline', 'kind')).to eq('csd')
  end

  it 'sin .cer: la fecha a mano; «Otro» pide nombre; y un archivo que no es certificado se rechaza' do
    post "#{base}/client_deadlines", params: { organization_id: organization.id, kind: 'other', expires_on: '2027-01-31' },
                                     headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
    post "#{base}/client_deadlines", params: { organization_id: organization.id, kind: 'other', label: 'Poder notarial',
                                               expires_on: '2027-01-31' }, headers: headers
    expect(response.parsed_body.dig('deadline', 'name')).to eq('Poder notarial')

    bad = Rack::Test::UploadedFile.new(StringIO.new('no soy un certificado'), 'application/octet-stream', original_filename: 'x.key')
    post "#{base}/client_deadlines", params: { organization_id: organization.id, certificate: bad }, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('.cer')

    get "#{base}/client_deadlines", headers: headers
    expect(response.parsed_body['deadlines'].pluck('organization')).to eq(['Abarrotes Luna'])
  end

  it 'avisa una vez por escalón: 60 días solo al responsable; 30, 7 y el día también al cliente' do # rubocop:disable RSpec/MultipleExpectations
    ClientDeadline.where.not(account_id: account.id).delete_all # la base es compartida; se deshace al terminar
    notice = instance_double(CustomerNotice, deliver: :sent)
    allow(CustomerNotice).to receive(:new).and_return(notice)
    deadline = ClientDeadline.create!(account: account, organization: organization, kind: 'efirma', expires_on: Date.new(2027, 3, 31))
    tasks = -> { CaseTask.where(account_id: account.id) }
    run = ->(day) { ClientDeadlines::DailyJob.perform_now(day) }

    expect { run.call(Date.new(2027, 1, 1)) }.not_to(change { tasks.call.count }) # faltan 89 días
    expect { run.call(Date.new(2027, 2, 1)) }.to(change { tasks.call.count }.by(1)) # 58: escalón 60
    expect(notice).not_to have_received(:deliver)
    expect { run.call(Date.new(2027, 2, 2)) }.not_to(change { tasks.call.count }) # ya avisado
    expect { run.call(Date.new(2027, 3, 5)) }.to(change { tasks.call.count }.by(1)) # 26: escalón 30
    expect(notice).to have_received(:deliver).once
    expect(tasks.call.last).to have_attributes(assignee: admin, title: include('e.firma', 'Abarrotes Luna'))
    run.call(Date.new(2027, 3, 31))
    expect(deadline.reload.notified_days).to eq(0)
    expect { run.call(Date.new(2027, 4, 2)) }.not_to(change { tasks.call.count })
  end

  it 'el cliente la ve en su portal' do
    ClientDeadline.create!(account: account, organization: organization, kind: 'csd', expires_on: 20.days.from_now.to_date, rfc: 'LURR800101AB1')
    link = ClientPortalLink.for!(account: account, organization: organization)
    get "/cliente/#{link.token}"
    expect(response.body).to include('Tus vencimientos', 'Sello digital (CSD)', 'renuévala pronto')
  end

  it 'sin Obligaciones no deja entrar' do
    capability_off(:obligations)
    get "#{base}/client_deadlines", headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
