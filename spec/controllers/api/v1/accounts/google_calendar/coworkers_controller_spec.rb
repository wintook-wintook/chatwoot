# frozen_string_literal: true

require 'rails_helper'

# fix/calendario_google F2 — compañeros vistos con la conexión de quien mira.
RSpec.describe 'Google Calendar coworkers API', type: :request do
  let(:account) { create(:account) }
  let(:viewer) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:beto) { create(:user, account: account, role: :agent, name: 'Beto') }
  let(:caro) { create(:user, account: account, role: :agent, name: 'Caro') }
  let(:dani) { create(:user, account: account, role: :agent, name: 'Dani') }
  let(:outsider) { create(:user, account: create(:account), role: :agent, name: 'Otro') }
  let(:google) { instance_double(GoogleCalendarService) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/google_calendar" }
  let!(:viewer_integration) { connect(viewer, 'ana@gmail.com') }

  def connect(user, email, acc = account)
    UserCalendarIntegration.create!(user: user, account: acc, google_email: email, tokens: { 'access_token' => 't' })
  end

  def as_seller(user)
    seller = AccessRole.for_account(account).find { |role| role.key == 'seller' }
    user.account_users.find_by(account: account).update!(access_role: seller)
  end

  def google_answers(map)
    allow(google).to receive(:list_shared_events) do |calendar_id:, **|
      map.fetch(calendar_id) { { code: 404, access_role: nil, items: [] } }
    end
  end

  before do
    connect(beto, 'beto@gmail.com')
    connect(caro, 'caro@gmail.com')
    dani # sin Google
    connect(outsider, 'otro@gmail.com', outsider.accounts.first)
    allow(GoogleCalendarService).to receive(:new).and_return(google)
  end

  describe 'GET /coworkers' do
    it 'pide sesión' do
      get "#{base_url}/coworkers"
      expect(response).to have_http_status(:unauthorized)
    end

    it 'pide que quien mira tenga Google conectado si su rol solo ve su propia Agenda' do
      viewer_integration.destroy!
      as_seller(viewer)
      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    # 2026-12-02 — sin Google, quien ve la Agenda de todos ve lo de Kontrolya de sus compañeros.
    it 'sin Google de quien mira, si ve la Agenda de todos, lista a los compañeros sin consultar Google' do
      viewer_integration.destroy!
      CaseMeeting.create!(account: account, title: 'Junta', organizer: dani, starts_at: 5.minutes.ago, ends_at: 5.minutes.from_now)

      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      body = response.parsed_body
      expect(body).to include('google_email' => nil, 'team_agenda' => true)
      rows = body['coworkers'].index_by { |r| r['agent_id'] }
      expect(rows[beto.id]).to include('access' => 'viewer_not_connected', 'busy_now' => false)
      expect(rows[dani.id]).to include('access' => 'not_connected', 'busy_now' => true, 'agenda' => true)
      expect(GoogleCalendarService).not_to have_received(:new)
    end

    it 'pide reconectar si el permiso de Google de quien mira venció' do
      allow(GoogleCalendarService).to receive(:new).and_raise('Token refresh failed: invalid_grant')
      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('reconnect')
    end

    it 'lista a los compañeros de la cuenta con lo que cada uno compartió' do
      now = Time.current
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'writer',
                              items: [{ 'id' => 'x', 'summary' => 'Visita',
                                        'start' => { 'dateTime' => (now - 5.minutes).iso8601 },
                                        'end' => { 'dateTime' => (now + 5.minutes).iso8601 } }] }
      )

      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      body = response.parsed_body
      expect(body['google_email']).to eq('ana@gmail.com')
      rows = body['coworkers'].index_by { |r| r['agent_id'] }
      expect(rows.keys).to contain_exactly(beto.id, caro.id, dani.id)
      expect(rows[beto.id]).to include('access' => 'details', 'can_schedule' => true, 'busy_now' => true)
      expect(rows[caro.id]).to include('access' => 'none', 'can_schedule' => false, 'busy_now' => false)
      expect(rows[dani.id]).to include('access' => 'not_connected')
      expect(body.to_s).not_to include('beto@gmail.com')
    end

    it 'solo arma la conexión de quien mira, nunca la de un compañero' do
      google_answers({})
      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json
      expect(GoogleCalendarService).to have_received(:new).once.with(viewer_integration)
    end
  end

  describe 'GET /coworkers/events' do
    it 'devuelve eventos solo de compañeros palomeados de la misma cuenta' do
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'freeBusyReader',
                              items: [{ 'id' => 'b1', 'start' => { 'dateTime' => '2026-11-26T08:00:00-06:00' },
                                        'end' => { 'dateTime' => '2026-11-26T09:00:00-06:00' } }] }
      )

      get "#{base_url}/coworkers/events",
          params: { agent_ids: [beto.id, outsider.id], start: '2026-11-23T00:00:00Z', end: '2026-11-30T00:00:00Z' },
          headers: viewer.create_new_auth_token

      expect(response).to have_http_status(:success)
      rows = response.parsed_body['coworkers']
      expect(rows.pluck('agent_id')).to eq([beto.id])
      expect(rows.first).to include('access' => 'free_busy')
      expect(rows.first['events'].first).to include('id' => 'b1', 'summary' => nil, 'private' => true)
      expect(rows.first).not_to have_key('google_email')
      expect(google).to have_received(:list_shared_events).once
    end

    # feat/ventana_evento_calendario F5 — lo que hace falta para cancelar o eliminar.
    it 'marca la serie, cuántos invitados tiene y si es una tarea agendada (sigue agendada)' do
      meeting = CaseMeeting.create!(account: account, title: 'Visita', organizer: beto, google_event_id: 'b1',
                                    starts_at: 1.day.from_now, ends_at: 25.hours.from_now)
      CaseMeeting.create!(account: account, title: 'Vieja', organizer: beto, google_event_id: 'b2', status: :cancelled,
                          starts_at: 1.day.from_now, ends_at: 25.hours.from_now)
      when_ = { 'start' => { 'dateTime' => '2026-11-26T08:00:00-06:00' }, 'end' => { 'dateTime' => '2026-11-26T09:00:00-06:00' } }
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'writer',
                              items: [{ 'id' => 'b1', 'summary' => 'Visita', **when_ },
                                      { 'id' => 'b2', 'summary' => 'Vieja', **when_ },
                                      { 'id' => 's_1', 'summary' => 'Junta', 'recurringEventId' => 's', **when_,
                                        'attendees' => [{ 'email' => 'beto@gmail.com', 'organizer' => true },
                                                        { 'email' => 'x@y.com' }, { 'email' => 'sala@r.com', 'resource' => true }] }] }
      )

      get "#{base_url}/coworkers/events", params: { agent_ids: [beto.id] }, headers: viewer.create_new_auth_token

      events = response.parsed_body['coworkers'].first['events'].index_by { |e| e['id'] }
      expect(events['b1']['agenda_item']).to include('id' => meeting.id, 'title' => 'Visita', 'series' => false,
                                                     'has_client' => false)
      expect(events['b2']).not_to have_key('agenda_item')
      expect(events['s_1']).to include('recurring_event_id' => 's', 'guests' => 1)
    end
  end

  # 2026-12-02 — «Ver calendario de otro» también con lo de Kontrolya.
  describe 'GET /coworkers/events con tareas agendadas de Kontrolya' do
    let(:range) { { start: '2026-11-23T00:00:00Z', end: '2026-11-30T00:00:00Z' } }
    let(:at) { Time.zone.parse('2026-11-26T15:00:00Z') }

    def meeting(organizer, title, **extra)
      CaseMeeting.create!(account: account, title: title, organizer: organizer, starts_at: at, ends_at: at + 1.hour, **extra)
    end

    it 'agrega las de compañeros sin Google, las que no llegaron a Google y donde participan, sin repetir el espejo' do
      mirrored = meeting(beto, 'Visita', google_event_id: 'g1', description: 'Llevar catálogo')
      local = meeting(beto, 'Llamada interna', description: 'Ver https://x.com')
      as_participant = meeting(caro, 'Capacitación')
      CaseMeetingParticipant.create!(account: account, case_meeting: as_participant, user: dani)
      meeting(dani, 'Cancelada', status: :cancelled)
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'freeBusyReader',
                              items: [{ 'id' => 'g1', 'start' => { 'dateTime' => at.iso8601 }, 'end' => { 'dateTime' => (at + 1.hour).iso8601 } }] }
      )

      get "#{base_url}/coworkers/events", params: range.merge(agent_ids: [beto.id, dani.id]), headers: viewer.create_new_auth_token

      rows = response.parsed_body['coworkers'].index_by { |r| r['agent_id'] }
      beto_events = rows[beto.id]['events'].index_by { |e| e['id'] }
      expect(beto_events.keys).to contain_exactly('g1', "agenda-#{local.id}")
      expect(beto_events['g1']).to include('summary' => 'Visita', 'private' => false, 'description' => 'Llevar catálogo')
      expect(beto_events['g1']['agenda_item']).to include('id' => mirrored.id)
      expect(beto_events["agenda-#{local.id}"]).to include('summary' => 'Llamada interna', 'source' => 'kontrolya',
                                                           'description' => 'Ver https://x.com')
      expect(rows[dani.id]).to include('access' => 'not_connected')
      expect(rows[dani.id]['events'].pluck('summary')).to eq(['Capacitación'])
    end

    it 'con Agenda en «solo lo suyo» no muestra las de Kontrolya (solo lo que Google comparte)' do
      as_seller(viewer)
      meeting(dani, 'Junta')
      google_answers({})

      get "#{base_url}/coworkers/events", params: range.merge(agent_ids: [beto.id, dani.id]), headers: viewer.create_new_auth_token

      rows = response.parsed_body['coworkers']
      expect(rows.pluck('agent_id')).to eq([beto.id])
      expect(rows.first['events']).to eq([])
    end

    # 2026-12-07 — aunque solo vea lo suyo, ve las tareas del compañero donde participa (o es responsable).
    it 'con «solo lo suyo» sí ve las tareas del compañero donde participa, con liga, invitados y cliente' do
      as_seller(viewer)
      contact = create(:contact, account: account, name: 'Cliente Uno')
      shared = meeting(dani, 'Demo Calendly', contact: contact, meeting_url: 'https://meet.google.com/abc',
                                              attendee_emails: ['cliente@x.com'], description: 'Respuestas largas')
      CaseMeetingParticipant.create!(account: account, case_meeting: shared, user: viewer)
      meeting(dani, 'Ajena')
      google_answers({})

      get "#{base_url}/coworkers/events", params: range.merge(agent_ids: [dani.id]), headers: viewer.create_new_auth_token

      event = response.parsed_body['coworkers'].first['events'].sole
      expect(event).to include('summary' => 'Demo Calendly', 'description' => 'Respuestas largas', 'client_name' => 'Cliente Uno',
                               'meeting_url' => 'https://meet.google.com/abc', 'attendee_emails' => ['cliente@x.com'])
      # Participar no basta para cambiarla (sin Agenda en «Todo» ni «Hacer cambios»).
      expect(event['agenda_item']).to include('id' => shared.id, 'can_edit' => false, 'status' => 'scheduled')
    end

    it 'can_edit: con Agenda en «Todo» o con «Hacer cambios» del responsable en Google' do
      mirrored = meeting(beto, 'Visita', google_event_id: 'g1')
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'writer',
                              items: [{ 'id' => 'g1', 'summary' => 'Visita', 'start' => { 'dateTime' => at.iso8601 },
                                        'end' => { 'dateTime' => (at + 1.hour).iso8601 } }] }
      )
      as_seller(viewer)

      get "#{base_url}/coworkers/events", params: range.merge(agent_ids: [beto.id]), headers: viewer.create_new_auth_token

      event = response.parsed_body['coworkers'].first['events'].sole
      expect(event['agenda_item']).to include('id' => mirrored.id, 'can_edit' => true)
    end

    it 'el estado de cada compañero dice que siempre se ven las tareas compartidas' do
      as_seller(viewer)
      google_answers({})

      get "#{base_url}/coworkers", headers: viewer.create_new_auth_token, as: :json

      expect(response.parsed_body['coworkers']).to all(include('shared_agenda' => true, 'agenda' => false))
    end
  end

  describe 'GET /availability (D1)' do
    before { allow(google).to receive(:free_busy).and_return({ 'calendars' => { 'primary' => { 'busy' => [{ 'start' => 's', 'end' => 'e' }] } } }) }

    it 'solo incluye compañeros que compartieron al menos libre/ocupado, y mi propio ocupado' do
      google_answers(
        'beto@gmail.com' => { code: 200, access_role: 'freeBusyReader',
                              items: [{ 'id' => 'b1', 'start' => { 'dateTime' => '2026-11-26T08:00:00-06:00' },
                                        'end' => { 'dateTime' => '2026-11-26T09:00:00-06:00' } }] }
      )

      get "#{base_url}/availability", headers: viewer.create_new_auth_token, as: :json

      rows = response.parsed_body['availability'].index_by { |r| r['agent_id'] }
      expect(rows.keys).to contain_exactly(viewer.id, beto.id)
      expect(rows[beto.id]['busy']).to eq([{ 'start' => '2026-11-26T08:00:00-06:00', 'end' => '2026-11-26T09:00:00-06:00' }])
      expect(GoogleCalendarService).to have_received(:new).once.with(viewer_integration)
    end

    it 'sin Google conectado no muestra el ocupado de nadie' do
      viewer_integration.destroy!
      get "#{base_url}/availability", headers: viewer.create_new_auth_token, as: :json
      expect(response.parsed_body['availability']).to eq([])
    end
  end

  # F3b — «Agendar a»: el evento va al calendario del compañero, creado con MI conexión.
  describe 'POST /events con agent_id' do
    let(:guard) { instance_double(GoogleCalendarScheduleGuard) }
    let(:beto_integration) { UserCalendarIntegration.find_by(user: beto) }
    let(:payload) { { summary: 'Visita', start_time: '2026-11-26T07:00:00-06:00', end_time: '2026-11-26T07:15:00-06:00' } }

    before do
      allow(GoogleCalendarScheduleGuard).to receive(:new).and_return(guard)
      allow(guard).to receive(:call).and_return(guard)
      allow(google).to receive(:create_event).and_return({ 'id' => 'e1' })
    end

    it 'con permiso crea en el calendario del compañero, sin invitarme' do
      allow(guard).to receive_messages(ok?: true, coworker_integration: beto_integration)
      post "#{base_url}/events", params: payload.merge(agent_id: beto.id), headers: viewer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:created)
      expect(google).to have_received(:create_event).with(hash_including(calendar_id: 'beto@gmail.com', attendees: []))
      expect(GoogleCalendarService).to have_received(:new).with(viewer_integration)
    end

    it 'sin permiso responde 403 con el motivo y no crea nada' do
      allow(guard).to receive_messages(ok?: false, error: 'Tu compañero no te dio permiso')
      post "#{base_url}/events", params: payload.merge(agent_id: beto.id), headers: viewer.create_new_auth_token, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['error']).to eq('Tu compañero no te dio permiso')
      expect(google).not_to have_received(:create_event)
    end

    it 'sin agent_id (o para mí) crea en mi calendario como siempre' do
      post "#{base_url}/events", params: payload.merge(agent_id: viewer.id), headers: viewer.create_new_auth_token, as: :json

      expect(google).to have_received(:create_event).with(hash_including(calendar_id: 'primary'))
      expect(GoogleCalendarScheduleGuard).not_to have_received(:new)
    end
  end
end
