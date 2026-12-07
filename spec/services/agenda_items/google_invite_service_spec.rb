# frozen_string_literal: true

require 'rails_helper'

# Agenda (2026-12-07) — invitar en Google a los participantes de un evento ligado (Calendly):
# solo los invitados, conservando los que ya tenía, sin título ni descripción y sin correos.
RSpec.describe AgendaItems::GoogleInviteService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:integration) do
    UserCalendarIntegration.create!(account: account, user: user, google_email: 'yo@x.com',
                                    tokens: { 'access_token' => 't', 'expires_at' => 1.hour.from_now.iso8601 })
  end
  let(:service) { described_class.new(integration) }
  let(:event) do
    { 'id' => 'cal1', 'summary' => 'Demo', 'description' => 'De Calendly',
      'attendees' => [{ 'email' => 'cliente@x.com', 'responseStatus' => 'accepted' }] }
  end

  before do
    allow(integration).to receive(:token_expired?).and_return(false)
    allow(service).to receive(:get_event).and_return(event)
    allow(service).to receive(:patch)
  end

  it 'agrega a los que faltan y deja a los que ya estaban con su respuesta' do
    expect(service.add_attendees('cal1', ['Beto@x.com', 'cliente@x.com'], calendar_id: 'primary')).to be(true)

    expect(service).to have_received(:patch).with(
      '/calendars/primary/events/cal1',
      { attendees: [{ 'email' => 'cliente@x.com', 'responseStatus' => 'accepted' }, { email: 'beto@x.com' }] },
      query: { sendUpdates: 'none' }
    )
  end

  it 'si ya están todos no toca el evento' do
    expect(service.add_attendees('cal1', ['cliente@x.com'])).to be(false)
    expect(service).not_to have_received(:patch)
  end
end
