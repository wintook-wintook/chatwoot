require 'rails_helper'

# GO1 y GO2 (docs/dali_terceros_y_correo_plan.md §6): lo que contesta Google en ese momento.
RSpec.describe Support::GoogleLive do
  let(:account) { create(:account).tap { |a| a.enable_features!('google_calendar') } }
  let(:pedro) { create(:user, account: account, role: :administrator, name: 'Pedro') }
  let(:ana) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:tokens) { { 'access_token' => 't', 'expires_at' => 1.hour.from_now.iso8601 } }
  let(:list) { 'https://www.googleapis.com/calendar/v3/users/me/calendarList' }
  let(:json) { { 'Content-Type' => 'application/json' } }
  let(:scope) { { account: account, user: pedro, grant: Access::Grant.for(account.account_users.find_by(user: pedro)) } }

  before do
    UserCalendarIntegration.create!(account: account, user: pedro, google_email: 'p@x.com', tokens: tokens, enabled_calendar_ids: %w[p@x.com viejo])
  end

  def calendars(status: 200, items: [{ id: 'p@x.com', summary: 'Yo', primary: true }, { id: 'v', summary: 'Ventas' }], body: nil)
    stub_request(:get, list).to_return(status: status, body: body || { items: items }.to_json, headers: json)
  end

  def codes(**args) = Support::Checks::Calendar.new(**scope).call(**args).findings.map(&:code)

  it '«no veo un calendario»: el que ya no está y los que no eligió; si Google rechaza, no dice conectado' do
    calendars
    expect(codes).to include('calendar.connected', 'calendar.gone', 'calendar.not_picked')
    calendars(status: 401, body: '{"error":{"status":"UNAUTHENTICATED"}}')
    travel 1.minute
    expect(codes).to include('calendar.google_error')
    expect(codes).not_to include('calendar.connected')
  end

  it 'el compañero: no compartido, solo ocupado, o puedes agendarle; siempre con la conexión de quien pregunta' do
    calendars
    UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@x.com', tokens: { 'access_token' => 'de-ana' })
    events = %r{calendars/ana(@|%40)x\.com/events}
    stub_request(:get, events).to_return(status: 404)
    expect(codes(coworker: 'Ana')).to eq(['calendar.coworker.not_shared'])
    stub_request(:get, events).to_return(status: 200, body: { accessRole: 'freeBusyReader' }.to_json, headers: json)
    found = Support::Checks::Calendar.new(**scope).call(coworker: 'Ana').findings.first
    expect(found).to have_attributes(status: 'warn', title: include('sin títulos'))
    expect(a_request(:get, events).with(headers: { 'Authorization' => 'Bearer t' })).to have_been_made.twice
  end

  it 'el archivo de una fuente: cambió después de sincronizar, está en la papelera, o no se ve con su cuenta' do
    source = create(:knowledge_source, account: account, name: 'Precios', source_type: 'google_doc', config: { 'file_id' => 'f1' })
    source.update_columns(sync_status: 'synced', last_synced_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    file = %r{drive/v3/files/f1}
    check = lambda {
      Support::Checks::Knowledge.new(**scope).call(source: 'Precios').findings.map do |item|
        item.code.delete_prefix('knowledge.source.')
      end
    }
    stub_request(:get, file).to_return(status: 200, body: { modifiedTime: Time.current.iso8601 }.to_json, headers: json)
    expect(check.call).to include('changed')
    stub_request(:get, file).to_return(status: 200, body: { trashed: true }.to_json, headers: json)
    expect(check.call).to include('trashed')
    stub_request(:get, file).to_return(status: 404, body: 'not found')
    expect(check.call).to include('not_visible')
  end

  it 'la hoja que llena lo que se lee' do
    source = create(:knowledge_source, account: account, name: 'Lista', source_type: 'google_sheet', config: {})
    source.google_sheet_rows.create!(account_id: account.id, row_index: 0, data: (1..26).index_by { |n| "c#{n}" })
    findings = Support::Checks::GoogleFile.new(source, integration: nil).findings
    expect(findings.map(&:code)).to eq(['knowledge.source.cut'])
  end

  it 'cada error dice de quién es' do
    expect(%i[reconnect limit ours].map { |kind| GoogleErrorReason.owner(kind) }).to eq(%i[yours google ours])
  end
end
