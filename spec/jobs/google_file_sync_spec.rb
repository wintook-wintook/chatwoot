require 'rails_helper'

# GO0 (docs/dali_terceros_y_correo_plan.md §6): la sincronización siempre termina en «lista» o en «falló», con su motivo.
RSpec.describe GoogleFileSync do
  let(:account) { create(:account) }
  let(:docs) { instance_double(GoogleDocsService, export_text: 'Horario: 9 a 6', file_metadata: { 'name' => 'Manual' }) }
  let(:sheets) { instance_double(GoogleSheetsService, read_table: { headers: %w[a], rows: [{ 'a' => '1' }] }, file_metadata: {}) }
  let(:connected) { true }
  let(:embedding) { Array.new(1536, 0.0) }

  before do
    allow(GoogleDocsService).to receive(:new).and_return(docs)
    allow(GoogleSheetsService).to receive(:new).and_return(sheets)
    [GoogleDocSyncJob, GoogleSheetSyncJob].each do |job|
      allow_any_instance_of(job).to receive(:generate_embedding).and_return(embedding) # rubocop:disable RSpec/AnyInstance
    end
    next unless connected

    UserCalendarIntegration.create!(account: account, user: create(:user, account: account), google_email: 'a@x.com', tokens: {})
  end

  def sync(type, config = {})
    source = create(:knowledge_source, account: account, source_type: type, name: "#{type} #{SecureRandom.hex(3)}", sync_status: 'syncing',
                                       config: { 'file_id' => 'f1', 'last_error' => 'viejo' }.merge(config))
    job = type == 'google_doc' ? GoogleDocSyncJob : GoogleSheetSyncJob
    job.perform_now(action: 'upsert', source_id: source.id, account_id: account.id)
    source.reload
  end

  def failed(kind) = have_attributes(sync_status: 'error', last_synced_at: nil, config: include('last_error_kind' => kind))

  it 'bien: lista y sin el error anterior' do
    %w[google_doc google_sheet].each do |type|
      source = sync(type)
      expect(source).to have_attributes(sync_status: 'idle', last_synced_at: be_present)
      expect(source.config).not_to include('last_error')
    end
  end

  it 'sin liga, documento vacío o Google con error: falló y dice por qué' do
    expect(sync('google_sheet', 'file_id' => '')).to failed('no_file')
    allow(docs).to receive(:export_text).and_return("\xEF\xBB\xBF  \n")
    expect(sync('google_doc')).to failed('empty')
    allow(sheets).to receive(:read_table).and_raise('Sheets API error 429: quota')
    expect(sync('google_sheet')).to failed('limit')
  end

  context 'without Google connected' do
    let(:connected) { false }

    it 'no se queda sincronizando' do
      %w[google_doc google_sheet].each { |type| expect(sync(type)).to failed('not_connected') }
    end
  end

  context 'when OpenAI does not process it' do
    let(:embedding) { nil }

    it 'no dice que está al día; una hoja en modo Datos sí se puede consultar' do
      %w[google_doc google_sheet].each { |type| expect(sync(type)).to failed('openai') }
      expect(sync('google_sheet', 'sheet_mode' => 'data')).to have_attributes(sync_status: 'idle')
    end
  end
end
