# frozen_string_literal: true

require 'rails_helper'

# Agenda (2026-12-07) — quién cambia una tarea agendada: su responsable, quien tiene la Agenda en
# «Todo» o a quien el responsable le dio «Hacer cambios» en Google. «Ver» ya no escribe.
RSpec.describe 'Agenda Items API · quién la cambia' do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:owner) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Cliente Uno') }
  let(:base) { "/api/v1/accounts/#{account.id}/agenda_items" }
  let(:headers) { agent.create_new_auth_token }
  let(:ajena) do
    CaseMeeting.create!(account: account, contact: contact, title: 'Visita', organizer: owner, meeting_url: 'https://meet.google.com/abc',
                        starts_at: 1.day.from_now, ends_at: 25.hours.from_now)
  end

  def agenda_level(level)
    role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
    role.update!(areas: role.areas.merge('agenda' => level))
    account.account_users.find_by(user: agent).update!(access_role: role)
  end

  def guard_says(allowed)
    guard = instance_double(GoogleCalendarScheduleGuard, ok?: allowed)
    allow(GoogleCalendarScheduleGuard).to receive(:new).and_return(guard)
    allow(guard).to receive(:call).and_return(guard)
  end

  describe 'PATCH' do
    it 'con Agenda en «Ver» no la cambia (antes sí podía)' do
      agenda_level('view')
      guard_says(false)

      patch "#{base}/#{ajena.id}", params: { title: 'Otra' }, headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(ajena.reload.title).to eq('Visita')
    end

    it 'con Agenda en «Todo» la cambia' do
      agenda_level('all')

      patch "#{base}/#{ajena.id}", params: { title: 'Otra', description: 'Nueva' }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(ajena.reload).to have_attributes(title: 'Otra', description: 'Nueva')
    end

    it 'con «Hacer cambios» del responsable en Google la mueve aunque solo vea lo suyo' do
      agenda_level('own')
      guard_says(true)

      patch "#{base}/#{ajena.id}", params: { starts_at: 2.days.from_now, ends_at: 49.hours.from_now }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(GoogleCalendarScheduleGuard).to have_received(:new).with(account: account, viewer: agent, agent_id: owner.id)
    end

    it 'el participante sin permiso no la cambia' do
      agenda_level('own')
      guard_says(false)
      CaseMeetingParticipant.create!(account: account, case_meeting: ajena, user: agent)

      patch "#{base}/#{ajena.id}", params: { title: 'Otra' }, headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET' do
    it 'una: con liga, cliente y si la puedo cambiar' do
      agenda_level('all')

      get "#{base}/#{ajena.id}", headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['agenda_item']).to include('id' => ajena.id, 'can_edit' => true, 'client_name' => 'Cliente Uno',
                                                             'meeting_url' => 'https://meet.google.com/abc')
    end

    it 'una ajena con «solo lo suyo» y sin permiso de Google: no la ve' do
      agenda_level('own')
      guard_says(false)

      get "#{base}/#{ajena.id}", headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
    end

    it 'en la lista, la mía se puede cambiar y en la que solo participo no (sin Agenda en «Todo»)' do
      agenda_level('own')
      mia = CaseMeeting.create!(account: account, title: 'Mía', organizer: agent, starts_at: 1.day.from_now, ends_at: 25.hours.from_now)
      CaseMeetingParticipant.create!(account: account, case_meeting: ajena, user: agent)

      get base, params: { start: Time.current.iso8601, end: 3.days.from_now.iso8601 }, headers: headers

      items = response.parsed_body['agenda_items'].index_by { |i| i['id'] }
      expect(items[mia.id]['can_edit']).to be(true)
      expect(items[ajena.id]).to include('can_edit' => false, 'participating' => true)
    end
  end

  # Calendly: el evento de Google ligado invita en Google a los participantes (solo los invitados).
  describe 'desde un evento de Google con participantes' do
    let(:google) { instance_double(GoogleCalendarService) }

    before do
      UserCalendarIntegration.create!(account: account, user: agent, google_email: 'yo@x.com', tokens: {})
      allow(GoogleCalendarService).to receive(:new).and_return(google)
      allow(GoogleCalendarService).to receive(:meet_url_from).and_return('https://meet.google.com/xyz')
      allow(google).to receive(:get_event).and_return(
        'id' => 'cal1', 'summary' => 'Demo con Calendly', 'description' => 'Respuestas del formulario',
        'start' => { 'dateTime' => 1.day.from_now.iso8601 }, 'end' => { 'dateTime' => 25.hours.from_now.iso8601 },
        'attendees' => [{ 'email' => 'yo@x.com', 'self' => true }, { 'email' => 'cliente@x.com' }]
      )
    end

    it 'agenda la invitación en Google de sus participantes' do
      expect do
        post base, params: { google_event_id: 'cal1', participant_ids: [owner.id] }, headers: headers, as: :json
      end.to have_enqueued_job(AgendaItems::InviteParticipantsJob)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['agenda_item']).to include('meeting_url' => 'https://meet.google.com/xyz')
    end

    it 'sin participantes no toca los invitados de Google' do
      expect do
        post base, params: { google_event_id: 'cal1' }, headers: headers, as: :json
      end.not_to have_enqueued_job(AgendaItems::InviteParticipantsJob)
    end
  end
end
