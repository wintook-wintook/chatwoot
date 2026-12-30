require 'rails_helper'

# docs/agente_soporte_plan.md F16: «subí mi Excel y no entraron todos».
RSpec.describe Support::Checks::Imports do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }
  let(:keys) { %w[receivable_import demo_import].map { |kind| Support::ResourceStatus.key(kind, account.id) } }

  def codes(report) = report.findings.map(&:code)
  def by(report, code) = report.findings.find { |item| item.code == code }

  after { keys.each { |key| Redis::Alfred.delete(key) } }

  it 'sin importaciones' do
    expect(codes(check.call)).to eq(['import.none'])
  end

  it 'contactos: cuántas no entraron, agrupadas por motivo con sus filas (del CSV de rechazados)' do
    item = account.data_imports.create!(data_type: 'contacts', status: :completed, total_records: 5, processed_records: 2)
    csv = "name,email,errors\nAna,ana@,Email is invalid\nLuis,luis@,Email is invalid\n,x@y.com,\"Name can't be blank, Phone is invalid\"\n"
    item.failed_records.attach(io: StringIO.new(csv), filename: 'r.csv', content_type: 'text/csv')

    found = by(check.call(kind: 'contacts'), 'import.contacts.rejected')
    expect(found.title).to end_with('de 5 filas entraron 2; 3 no')
    expect(found.detail).to start_with('Email is invalid: 2 (Ana, Luis)').and include('Phone is invalid: 1 (x@y.com)')
  end

  it 'contactos: el archivo que no se pudo leer guarda su motivo' do
    item = account.data_imports.create!(data_type: 'contacts')
    item.import_file.attach(io: StringIO.new("name,email\n\"Ana,ana@x.com\n"), filename: 'c.csv', content_type: 'text/csv')
    DataImportJob.perform_now(item)
    expect(item.reload.processing_errors).to be_present
    expect(by(check.call, 'import.contacts.failed').detail).to eq(item.processing_errors)
  end

  it 'contactos: nuevos, actualizados y repetidos por separado, y la falla nuestra no es del archivo' do
    account.data_imports.create!(data_type: 'contacts', status: :completed, total_records: 120, processed_records: 120,
                                 updated_records: 18, duplicated_records: 7)
    expect(by(check.call(kind: 'contacts'), 'import.contacts.ok'))
      .to have_attributes(title: end_with('entraron los 113 contactos'),
                          detail: '95 nuevos · 18 ya existían y se actualizaron · 7 venían repetidos en el archivo.')

    account.data_imports.create!(data_type: 'contacts', status: :failed, processing_errors: I18n.t('data_import.unreadable.ours', locale: :es))
    expect(by(check.call(kind: 'contacts'), 'import.contacts.failed').action).to include('caso a soporte')
  end

  # M1 (docs/dali_terceros_y_correo_plan.md §5)
  it 'contactos: cuántos quedaron vacíos de importaciones pasadas, sin tocarlos' do
    account.data_imports.create!(data_type: 'contacts', status: :completed, created_at: 60.days.ago, updated_at: 60.days.ago + 5.minutes)
    empty = Array.new(2) { create(:contact, account: account, email: nil, phone_number: nil, identifier: nil, created_at: 60.days.ago + 1.minute) }
    create(:contact, account: account, email: nil, phone_number: nil, created_at: 10.days.ago)
    create(:conversation, account: account, contact: create(:contact, account: account, email: nil, created_at: 60.days.ago + 1.minute))
    expect(by(check.call(kind: 'contacts'), 'import.contacts.empty').title).to start_with('2 contactos importados quedaron sin correo')
    expect(Contact.where(id: empty).count).to eq(2)
  end

  it 'cobranza: filas rechazadas por motivo (sin contar folios repetidos) y el archivo que no entró' do
    account.receivable_imports.create!(source: 'upload', source_ref: 'cartera.xlsx', created_at: 1.hour.ago, stats: {
                                         rows: 4, valid: 2, errors: [{ row: 3, reason: 'falta el saldo' }, { row: 5, reason: 'falta el saldo' },
                                                                     { row: 6, reason: 'folio A1 repetido', duplicate: true }]
                                       })
    found = by(check.call(kind: 'receivables'), 'import.receivables.rejected')
    expect(found).to have_attributes(title: include('«cartera.xlsx»'), detail: 'falta el saldo: 2 (fila 3, fila 5)')

    Support::ResourceStatus.error!('receivable_import', account.id, 'Falta la columna «saldo»', context: 'nueva.xlsx')
    expect(by(check.call(kind: 'receivables'), 'import.receivables.failed').detail).to eq('«nueva.xlsx»: Falta la columna «saldo»')
  end

  it 'demo: todo o nada; dice por qué no entró hasta que una sí entra' do
    Support::ResourceStatus.error!('demo_import', account.id, 'Elige una bandeja para «WhatsApp»', context: 'archivo')
    expect(codes(check.call(kind: 'demo'))).to eq(['import.demo.failed'])
    Support::ResourceStatus.ok!('demo_import', account.id)
    expect(codes(check.call(kind: 'demo'))).to eq(['import.none'])
  end

  it 'solo Administradores' do
    agent = create(:user, account: account, role: :agent)
    grant = Access::Grant.for(account.account_users.find_by(user: agent))
    expect { described_class.new(account: account, user: agent, grant: grant).call }.to raise_error(ArgumentError, /Administrador/)
  end
end
