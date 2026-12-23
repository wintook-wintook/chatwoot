require 'rails_helper'

# docs/agente_soporte_plan.md F14: «no puedo subir el archivo».
RSpec.describe Support::Checks::Files do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def codes(report) = report.findings.map(&:code)

  it 'el espacio, los topes y si ESE archivo entra' do
    report = check.call(file_name: 'respaldo.exe', size_mb: 1)
    expect(codes(report)).to eq(%w[files.storage.ok files.limits files.file.blocked])
    expect(report.findings.last.title).to include('«respaldo.exe» no entra')

    expect(codes(check.call(file_name: 'video.mp4', size_mb: 40))).to include('files.file.blocked')
    expect(codes(check.call(file_name: 'cotizacion.pdf', size_mb: 2))).to include('files.file.ok')
  end

  it 'con el espacio lleno lo dice y bloquea lo que se sube a mano' do
    allow_any_instance_of(Accounts::StorageUsage).to receive(:used).and_return(6.gigabytes) # rubocop:disable RSpec/AnyInstance
    report = check.call(file_name: 'cotizacion.pdf', size_mb: 1)
    expect(codes(report)).to include('files.storage.full', 'files.file.blocked')
  end
end
