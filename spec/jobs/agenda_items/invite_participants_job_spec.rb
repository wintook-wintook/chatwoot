# frozen_string_literal: true

require 'rails_helper'

# Agenda (2026-12-07) — tras ligar un evento de Google (Calendly) invita en Google a sus participantes.
RSpec.describe AgendaItems::InviteParticipantsJob do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:beto) { create(:user, account: account) }
  let(:invite) { instance_double(AgendaItems::GoogleInviteService, add_attendees: true) }

  it 'invita en Google a los participantes con Google conectado y limpia lo guardado de su calendario' do
    UserCalendarIntegration.create!(account: account, user: user, google_email: 'yo@x.com', tokens: {})
    UserCalendarIntegration.create!(account: account, user: beto, google_email: 'beto@x.com', tokens: {})
    meeting = CaseMeeting.create!(account: account, title: 'Demo', organizer: user, google_event_id: 'cal1', google_calendar_id: 'primary',
                                  starts_at: 1.day.from_now, ends_at: 25.hours.from_now)
    CaseMeetingParticipant.create!(account: account, case_meeting: meeting, user: beto)
    allow(AgendaItems::GoogleInviteService).to receive(:new).and_return(invite)
    allow(GoogleCalendarCoworkerService).to receive(:clear_cache_for)

    described_class.perform_now(meeting.id, user.id)

    expect(invite).to have_received(:add_attendees).with('cal1', ['beto@x.com'], calendar_id: 'primary')
    expect(GoogleCalendarCoworkerService).to have_received(:clear_cache_for).with('beto@x.com')
    expect(GoogleCalendarCoworkerService).to have_received(:clear_cache_for).with('yo@x.com')
  end
end
