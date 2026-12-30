require 'rails_helper'

# GO0 (docs/dali_terceros_y_correo_plan.md §6): si Google falla, la pantalla y Dali saben por qué.
RSpec.describe 'Google Calendar events API', type: :request do
  let(:account) { create(:account).tap { |item| item.enable_features!('google_calendar') } }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:google) { GoogleCalendarService.allocate }
  let!(:integration) do
    UserCalendarIntegration.create!(user: agent, account: account, google_email: 'ana@gmail.com', enabled_calendar_ids: %w[casa trabajo], tokens: {})
  end

  before { allow(GoogleCalendarService).to receive(:new).and_return(google) }
  after { Redis::Alfred.delete(Support::ResourceStatus.key('google', integration.id)) }

  def index
    get "/api/v1/accounts/#{account.id}/google_calendar/events", headers: agent.create_new_auth_token, as: :json
    response.parsed_body
  end

  def dali
    Support::Checks::Calendar.new(account: account, user: agent, grant: Access::Grant.for(account.account_users.find_by(user: agent)))
                             .call.findings.map(&:code)
  end

  it 'si falla un calendario, los demás se ven' do
    allow(google).to receive(:list_events) { |args| args[:calendar_id] == 'casa' ? raise('Google Calendar API error 404: x') : [{ 'id' => 'e1' }] }
    expect(index).to include('events' => [{ 'id' => 'e1', 'calendarId' => 'trabajo' }], 'failed_calendars' => ['casa'])
    expect(dali).to include('calendar.connected')
  end

  it 'conexión vencida: dice que hay que reconectar, y Dali ya no la da por buena hasta que vuelve' do
    allow(google).to receive(:list_events).and_raise('Token refresh failed: invalid_grant')
    expect(index).to include('reason' => 'reconnect', 'google_email' => 'ana@gmail.com')
    expect(response).to have_http_status(:unprocessable_entity)
    expect(dali).to include('calendar.google_error')

    travel_to(1.minute.from_now) do
      allow(google).to receive(:list_events).and_return([])
      index
      expect(dali).to include('calendar.connected')
    end
  end
end
