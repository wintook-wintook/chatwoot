require 'rails_helper'

# docs/agente_soporte_plan.md F15: agenda y Google Calendar.
RSpec.describe Support::Checks::Calendar do
  let(:account) { create(:account).tap { |a| a.enable_features!('google_calendar') } }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Pedro') }
  let(:check) { described_class.new(account: account, user: agent, grant: Access::Grant.for(account.account_users.find_by(user: agent))) }

  # Lo que contesta Google se prueba en google_live_spec.
  before { allow(Support::GoogleLive).to receive(:new).and_return(instance_double(Support::GoogleLive, calendars: [], shared: nil)) }

  def codes(report) = report.findings.map(&:code)

  def meeting!(title, **attrs)
    starts = 2.days.from_now.change(hour: 10)
    CaseMeeting.create!(account: account, organizer: agent, title: title, starts_at: starts, ends_at: starts + 1.hour, **attrs)
  end

  it 'sin Google conectado: lo dice y cuenta las que quedaron solo en el sistema' do
    meeting!('Visita', sync_status: :local_only)
    expect(codes(check.call)).to eq(%w[calendar.not_connected calendar.meetings.local_only])
  end

  it 'conectado: las que no llegaron a Google, agrupadas por motivo en palabras, y una a fondo' do
    UserCalendarIntegration.create!(account: account, user: agent, google_email: 'pedro@gmail.com', tokens: {})
    meeting!('Visita a Acme', sync_status: :failed, sync_error: 'Token refresh failed: {"error":"invalid_grant"}')
    meeting!('Demo', sync_status: :synced, attendee_emails: ['cliente@acme.com'])

    report = check.call
    expect(codes(report)).to eq(%w[calendar.connected calendar.meetings.failed])
    expect(report.findings.last).to have_attributes(title: '1 tarea agendada no llegó a Google: Google ya no acepta tu conexión',
                                                    action: include('Reconectar'))
    expect(check.call(meeting: 'acme').findings.first.code).to eq('calendar.meeting.failed')
    expect(check.call(meeting: 'demo').findings.first.detail).to include('cliente@acme.com')
  end

  it 'el calendario de un compañero: con la conexión de quien mira y lo que le compartió' do
    ana = create(:user, account: account, role: :agent, name: 'Ana López')
    expect(codes(check.call(coworker: 'ana'))).to eq(['calendar.coworker.you_not_connected'])

    UserCalendarIntegration.create!(account: account, user: agent, google_email: 'pedro@gmail.com', tokens: {})
    expect(codes(check.call(coworker: 'ana'))).to eq(['calendar.coworker.not_connected'])

    UserCalendarIntegration.create!(account: account, user: ana, google_email: 'ana@gmail.com', tokens: {})
    expect(check.call(coworker: 'ana').findings.first).to have_attributes(status: 'unknown', action: include('Compartir mi calendario'))
  end

  it 'sin Google Calendar en la cuenta' do
    account.disable_features!('google_calendar')
    expect(codes(check.call)).to include('calendar.feature_off')
  end
end
