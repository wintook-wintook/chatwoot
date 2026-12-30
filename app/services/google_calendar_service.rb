class GoogleCalendarService
  CALENDAR_API = 'https://www.googleapis.com/calendar/v3'.freeze
  TOKEN_URL    = 'https://oauth2.googleapis.com/token'.freeze

  def initialize(integration)
    @integration = integration
    refresh_token_if_needed
  end

  def list_events(calendar_id: 'primary', time_min:, time_max:)
    response = get(
      "/calendars/#{CGI.escape(calendar_id)}/events",
      timeMin: time_min.utc.iso8601,
      timeMax: time_max.utc.iso8601,
      singleEvents: true,
      orderBy: 'startTime'
    )
    response['items'] || []
  end

  # Calendario de OTRA persona leído con MI token (fix/calendario_google). Google decide qué
  # llega según lo que el dueño compartió: `accessRole` (freeBusyReader/reader/writer/owner)
  # y los eventos ya recortados (sin título si solo es libre/ocupado o si son privados).
  # No lanza en 404: «no compartido» es una respuesta normal, no un error.
  # => { code:, access_role:, items: }
  def list_shared_events(calendar_id:, time_min:, time_max:)
    response = HTTParty.get(
      "#{CALENDAR_API}/calendars/#{CGI.escape(calendar_id)}/events",
      headers: auth_headers,
      query: { timeMin: time_min.utc.iso8601, timeMax: time_max.utc.iso8601,
               singleEvents: true, orderBy: 'startTime', maxResults: 250 }
    )
    return { code: response.code, access_role: nil, items: [] } unless response.success?

    parsed = response.parsed_response
    { code: response.code, access_role: parsed['accessRole'], items: parsed['items'] || [] }
  end

  # Con quién comparto MI calendario (fix/calendario_google F3c). Solo el dueño puede leer y
  # cambiar estas reglas; Google las aplica igual que si se cambiaran en calendar.google.com.
  def list_acl(calendar_id: 'primary')
    get("/calendars/#{CGI.escape(calendar_id)}/acl")['items'] || []
  end

  # role: freeBusyReader | reader | writer. Sin correo de aviso (sendNotifications=false).
  # Cambia la regla si ya existe; si no (404), la crea.
  def upsert_acl_rule(email, role, calendar_id: 'primary')
    path = "/calendars/#{CGI.escape(calendar_id)}/acl"
    response = HTTParty.patch(
      "#{CALENDAR_API}#{path}/#{CGI.escape("user:#{email}")}",
      headers: auth_headers, body: { role: role }.to_json, query: { sendNotifications: false }
    )
    return response.parsed_response if response.success?
    raise "Google Calendar API error #{response.code}: #{response.body}" unless response.code == 404

    post(path, { role: role, scope: { type: 'user', value: email } }, query: { sendNotifications: false })
  end

  # Quitar a alguien que ya no estaba es éxito (delete devuelve :already_gone en 404/410).
  def delete_acl_rule(email, calendar_id: 'primary')
    delete("/calendars/#{CGI.escape(calendar_id)}/acl/#{CGI.escape("user:#{email}")}")
  end

  # @tickets_cases F3 — `recurrence`, `with_meet`, `location` y `send_updates` son
  # kwargs NUEVOS y opcionales: los llamadores existentes (events_controller y el
  # job de seguimientos) siguen funcionando igual.
  def create_event(calendar_id: 'primary', summary:, start_time: nil, end_time: nil, due_date: nil, end_date: nil,
                   all_day: false, description: nil, attendees: [], recurrence: nil, with_meet: false,
                   location: nil, send_updates: 'all')
    body = { summary: summary, description: description, location: location }

    if all_day
      body.merge!(all_day_window(due_date, start_time, end_date))
    else
      body[:start] = { dateTime: start_time.utc.iso8601, timeZone: 'UTC' }
      body[:end]   = { dateTime: end_time.utc.iso8601,   timeZone: 'UTC' }
      body[:attendees] = attendees.map { |email| { email: email } } if attendees.any?
    end

    # @tickets_cases F3 — RRULE del evento maestro de una serie: ["RRULE:FREQ=WEEKLY;…"].
    body[:recurrence] = Array(recurrence) if recurrence.present?
    # @tickets_cases F3 — liga de Meet. OJO: sin `conferenceDataVersion: 1` en el
    # query, Google acepta el body y devuelve el evento SIN liga, en silencio.
    body[:conferenceData] = meet_request if with_meet

    # sendUpdates=all: Google envía el correo de invitación (.ics) a TODOS los invitados,
    # de cualquier dominio (no solo gmail). Sin esto, los invitados no-Google no se enteran.
    post(
      "/calendars/#{CGI.escape(calendar_id)}/events",
      body.compact,
      query: { sendUpdates: send_updates, conferenceDataVersion: with_meet ? 1 : 0 }
    )
  end

  # @tickets_cases F3 — `location`, `recurrence` y `send_updates` son opcionales y
  # nuevos. `send_updates` lo decide el DIFF de la reunión (plan §10.2b): corregir
  # un typo del título no debe volver a escribirle al cliente.
  def update_event(event_id, calendar_id: 'primary', start_time:, end_time:, summary: nil, description: nil, attendees: nil,
                   location: nil, recurrence: nil, send_updates: 'all')
    body = {
      start: { dateTime: start_time.utc.iso8601, timeZone: 'UTC' },
      end:   { dateTime: end_time.utc.iso8601,   timeZone: 'UTC' }
    }
    body[:summary]     = summary     if summary
    body[:description] = description if description
    body[:location]    = location    unless location.nil?
    body[:attendees]   = attendees.map { |e| { email: e } } if attendees
    body[:recurrence]  = Array(recurrence) if recurrence.present?
    # sendUpdates: 'all' notifica por correo a los invitados; 'none' guarda en silencio.
    patch("/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}", body, query: { sendUpdates: send_updates })
  end

  # proyecto@hoja_buscar, pieza 4 — cambia solo el título (quitar «[TENTATIVO]»), sin
  # volver a escribirle a los invitados.
  def rename_event(event_id, summary:, calendar_id: 'primary')
    patch("/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}", { summary: summary },
          query: { sendUpdates: 'none' })
  end

  # Plan-Agenda A2 — solo la descripción: nunca le escribe a los invitados.
  def set_description(event_id, description:, calendar_id: 'primary')
    patch("/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}", { description: description },
          query: { sendUpdates: 'none' })
  end

  # @tickets_cases F3 — un evento suelto por id. Devuelve :already_gone si Google
  # responde 404/410, para no confundir "borrado" con "falló la API".
  def get_event(event_id, calendar_id: 'primary')
    response = HTTParty.get(
      "#{CALENDAR_API}/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}",
      headers: auth_headers
    )
    return :already_gone if [404, 410].include?(response.code)

    handle_response(response)
  end

  # @tickets_cases F3 — ocurrencias REALES de un evento recurrente: las materializa
  # Google, nosotros no reimplementamos el calendario. `list_events` NO sirve para
  # esto (usa singleEvents y nunca devuelve el maestro).
  def list_instances(event_id, calendar_id: 'primary', max_results: 250)
    response = HTTParty.get(
      "#{CALENDAR_API}/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}/instances",
      headers: auth_headers,
      query: { maxResults: max_results, showDeleted: true }
    )
    return :already_gone if [404, 410].include?(response.code)

    (handle_response(response)['items'] || [])
  end

  # @tickets_cases F3 — cancelar UNA ocurrencia de una serie NO es un DELETE sobre
  # el id de instancia (eso puede tumbar comportamiento inesperado en la serie):
  # es un PATCH con status=cancelled.
  def cancel_instance(instance_id, calendar_id: 'primary', send_updates: 'all')
    patch(
      "/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(instance_id)}",
      { status: 'cancelled' },
      query: { sendUpdates: send_updates }
    )
  end

  # Ventana de un evento de día completo (Google pide `date`, no `dateTime`, y el
  # fin es exclusivo: un día suelto termina al día siguiente).
  def all_day_window(due_date, start_time, end_date)
    date = due_date.presence || start_time&.to_date&.iso8601 || Time.zone.today.iso8601
    parsed_start = Date.parse(date)
    parsed_end = end_date.presence ? Date.parse(end_date) : nil
    final = (parsed_end && parsed_end > parsed_start ? parsed_end : parsed_start + 1)
    { start: { date: date }, end: { date: final.iso8601 } }
  end

  # Petición de Meet que Google resuelve al crear el evento.
  def meet_request
    {
      createRequest: {
        requestId: SecureRandom.uuid,
        conferenceSolutionKey: { type: 'hangoutsMeet' }
      }
    }
  end

  # ── @tickets_cases F7 · Push en tiempo real (plan §12) ────────────────────
  # Registra un canal de notificaciones para el calendario. UNO por integración,
  # nunca uno por reunión (eso agota la cuota). Google avisa "algo cambió"; el
  # ping NO dice qué, por eso después hay que preguntar con el syncToken.
  def watch_events(channel_id:, callback_url:, token:, calendar_id: 'primary', ttl: 7.days)
    post(
      "/calendars/#{CGI.escape(calendar_id)}/events/watch",
      {
        id: channel_id,
        type: 'web_hook',
        address: callback_url,
        token: token,
        params: { ttl: ttl.to_i.to_s }
      }
    )
  end

  # Cierra el canal. Si no se llama al desconectar la integración, Google sigue
  # mandando pings a un endpoint que ya no tiene tokens para atenderlos.
  def stop_channel(channel_id:, resource_id:)
    response = HTTParty.post(
      "#{CALENDAR_API}/channels/stop",
      headers: auth_headers,
      body: { id: channel_id, resourceId: resource_id }.to_json
    )
    return true if [200, 204, 404].include?(response.code)

    handle_response(response)
    true
  end

  # Lectura INCREMENTAL: solo lo que cambió desde el `sync_token`. Devuelve
  # `[items, next_sync_token]`; `:gone` si Google invalidó el token (410), que no
  # es un error fatal sino "haz un resync completo".
  def list_events_incremental(sync_token:, calendar_id: 'primary')
    response = HTTParty.get(
      "#{CALENDAR_API}/calendars/#{CGI.escape(calendar_id)}/events",
      headers: auth_headers,
      query: { syncToken: sync_token, singleEvents: true, showDeleted: true, maxResults: 250 }
    )
    return :gone if response.code == 410

    parsed = handle_response(response)
    [parsed['items'] || [], parsed['nextSyncToken']]
  end

  # Primer `syncToken` de la ventana futura, para arrancar el incremental.
  def initial_sync_token(calendar_id: 'primary', time_min: Time.current, days: 180)
    response = get(
      "/calendars/#{CGI.escape(calendar_id)}/events",
      timeMin: time_min.utc.iso8601,
      timeMax: (time_min + days.days).utc.iso8601,
      singleEvents: true,
      maxResults: 250
    )
    response['nextSyncToken']
  end

  # Liga de Meet de un evento: sale de conferenceData.entryPoints (tipo video) y,
  # de respaldo, del hangoutLink.
  def self.meet_url_from(event)
    return nil unless event.is_a?(Hash)

    entry = (event.dig('conferenceData', 'entryPoints') || [])
            .find { |e| e['entryPointType'] == 'video' }
    entry&.dig('uri').presence || event['hangoutLink'].presence
  end

  # Borra un evento. `delete` lanza ante un error real de la API; si Google responde
  # 404/410 (el evento ya no existe) lo tratamos como éxito idempotente. Por eso, si
  # no se levantó excepción, el evento ya no está en el calendario → devolvemos true.
  # @tickets_cases F3 — `send_updates` opcional: al cancelar la serie completa se
  # borra el MAESTRO con sendUpdates=all, y Google emite UN solo aviso por toda la
  # serie (nunca uno por ocurrencia).
  def delete_event(event_id, calendar_id: 'primary', send_updates: nil)
    query = send_updates ? { sendUpdates: send_updates } : {}
    delete("/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}", query: query)
    true
  end

  # Zona horaria de la cuenta de Google (la que el usuario ve en su Google Calendar).
  # Google muestra los eventos en ESTA zona sin importar el `timeZone` con que se creó el
  # evento. Anclar el bot a esta zona evita que la hora del chat y la del calendario difieran.
  # Devuelve el IANA tz (p.ej. "America/Mexico_City") o nil si la API falla.
  def account_timezone
    response = get('/users/me/settings/timezone')
    response['value'].presence
  rescue StandardError => e
    Rails.logger.warn "[GoogleCalendarService] ⚠️ account_timezone falló: #{e.message}"
    nil
  end

  def list_calendars
    response = get('/users/me/calendarList')
    (response['items'] || []).map do |cal|
      {
        id: cal['id'],
        summary: cal['summary'],
        description: cal['description'],
        time_zone: cal['timeZone'],
        background_color: cal['backgroundColor'] || '#6366f1',
        foreground_color: cal['foregroundColor'] || '#ffffff',
        primary: cal['primary'] || false,
        access_role: cal['accessRole']
      }
    end
  end

  # Crea un calendario secundario NUEVO (propio) en la cuenta, como "Crear calendario
  # nuevo" de Google. Google lo agrega automáticamente a la calendarList del creador.
  # Devuelve el calendario creado (incluye su id). El color NO es del calendario sino
  # de la calendarList: se aplica aparte con set_calendar_color.
  def create_calendar(summary, description: nil, time_zone: nil)
    body = { summary: summary }
    body[:description] = description if description.present?
    body[:timeZone]    = time_zone  if time_zone.present?
    post('/calendars', body)
  end

  # PATCH del recurso Calendars: nombre, descripción y zona horaria de un calendario propio.
  # description = '' borra la descripción; timeZone solo se toca si viene con valor.
  def update_calendar(calendar_id, summary: nil, description: nil, time_zone: nil)
    body = {}
    body[:summary]     = summary    unless summary.nil?
    body[:description] = description unless description.nil?
    body[:timeZone]    = time_zone  if time_zone.present?
    return if body.empty?

    patch("/calendars/#{CGI.escape(calendar_id)}", body)
  end

  # El color es una propiedad de la calendarList (por-usuario), no del calendario. Con
  # colorRgbFormat=true aceptamos un hex arbitrario; el color de texto se calcula por
  # contraste para que se lea bien.
  def set_calendar_color(calendar_id, background_color)
    patch(
      "/users/me/calendarList/#{CGI.escape(calendar_id)}",
      { backgroundColor: background_color, foregroundColor: contrast_color(background_color) },
      query: { colorRgbFormat: 'true' }
    )
  end

  def subscribe_calendar(calendar_id)
    response = HTTParty.post(
      "#{CALENDAR_API}/users/me/calendarList",
      headers: auth_headers,
      body: { id: calendar_id }.to_json
    )
    handle_response(response)
  end

  # Con bloque, el que falla se le avisa (id, error) y los demás se ven (GO0, docs/dali_terceros_y_correo_plan.md §6).
  def list_events_for_calendars(calendar_ids:, time_min:, time_max:)
    calendar_ids.flat_map do |cal_id|
      list_events(calendar_id: cal_id, time_min: time_min, time_max: time_max)
        .map { |e| e.merge('calendarId' => cal_id) }
    rescue StandardError => e
      raise unless block_given?

      yield(cal_id, e)
      []
    end.sort_by { |e| e.dig('start', 'dateTime') || e.dig('start', 'date') || '' }
  end

  def free_busy(calendars:, time_min:, time_max:)
    body = {
      timeMin: time_min.utc.iso8601,
      timeMax: time_max.utc.iso8601,
      items: calendars.map { |id| { id: id } }
    }
    response = HTTParty.post(
      "#{CALENDAR_API}/freeBusy",
      headers: auth_headers,
      body: body.to_json
    )
    handle_response(response)
  end

  def refresh_token_if_needed
    return unless @integration.token_expired?

    response = HTTParty.post(
      TOKEN_URL,
      body: {
        client_id:     GlobalConfigService.load('GOOGLE_OAUTH_CLIENT_ID', nil),
        client_secret: GlobalConfigService.load('GOOGLE_OAUTH_CLIENT_SECRET', nil),
        refresh_token: @integration.refresh_token,
        grant_type:    'refresh_token'
      }
    )

    raise "Token refresh failed: #{response.body}" unless response.success?

    parsed = response.parsed_response
    @integration.update_tokens(
      access_token: parsed['access_token'],
      expires_at:   Time.current + parsed['expires_in'].to_i.seconds
    )
  end

  private

  # Negro o blanco según la luminancia del fondo, para que el color de texto se lea.
  def contrast_color(hex)
    h = hex.to_s.delete('#')
    return '#1d1d1d' unless h.length == 6

    r, g, b = [h[0..1], h[2..3], h[4..5]].map { |c| c.to_i(16) }
    luminance = ((0.299 * r) + (0.587 * g) + (0.114 * b)) / 255.0
    luminance > 0.6 ? '#1d1d1d' : '#ffffff'
  end

  def get(path, params = {})
    response = HTTParty.get(
      "#{CALENDAR_API}#{path}",
      headers: auth_headers,
      query: params
    )
    handle_response(response)
  end

  def patch(path, body, query: {})
    response = HTTParty.patch(
      "#{CALENDAR_API}#{path}",
      headers: auth_headers,
      body: body.to_json,
      query: query
    )
    handle_response(response)
  end

  def post(path, body, query: {})
    response = HTTParty.post(
      "#{CALENDAR_API}#{path}",
      headers: auth_headers,
      body: body.to_json,
      query: query
    )
    handle_response(response)
  end

  def delete(path, query: {})
    response = HTTParty.delete("#{CALENDAR_API}#{path}", headers: auth_headers, query: query)
    # Un evento que ya no existe (404/410) es un borrado idempotente, no un error.
    return :already_gone if [404, 410].include?(response.code)

    handle_response(response)
  end

  def auth_headers
    {
      'Authorization' => "Bearer #{@integration.access_token}",
      'Content-Type'  => 'application/json'
    }
  end

  def handle_response(response)
    raise "Google Calendar API error #{response.code}: #{response.body}" unless response.success?

    response.parsed_response
  end
end
