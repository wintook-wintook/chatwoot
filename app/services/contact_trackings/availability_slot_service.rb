# frozen_string_literal: true

# proyecto@bot_seguimiento_calendar

module ContactTrackings
  class AvailabilitySlotService
    WORK_HOUR_START    = 9
    WORK_HOUR_END      = 18
    DEFAULT_DURATION   = 30  # minutos
    DAYS_AHEAD         = 5   # días hábiles a consultar
    MAX_SLOTS          = 5   # máximo de slots a retornar

    # `working_hours:` — colección de WorkingHour del inbox (Opción A). Si es nil/vacía, se
    # usa el horario por defecto (9–18, lun–vie). Quien llama solo lo pasa cuando el inbox
    # tiene working_hours_enabled?, así un inbox sin configurar mantiene el comportamiento previo.
    #
    # `booking_calendars:` — mapa { integration_id => [google_calendar_id, ...] } que define,
    # por agenda, en QUÉ calendarios se puede agendar. Cada calendario marcado es un RECURSO
    # independiente: se mira su disponibilidad por separado y la cita se crea en el que esté
    # libre (se reparte si hay varios). Si una agenda no figura en el mapa → modo legado: se
    # leen sus `enabled_calendar_ids` (unión) y la cita se crea en 'primary' (comportamiento previo).
    #
    # `working_hours: ALL_DAY` — proyecto@hoja_buscar, pieza 3 (@agendar_calendar(horario=24h)):
    # cualquier hora de cualquier día; el horario del canal no aplica.
    ALL_DAY = :all_day

    def initialize(calendar_integration_ids:, timezone: 'America/Mexico_City', slot_duration: DEFAULT_DURATION,
                   working_hours: nil, booking_calendars: {})
      @calendar_integration_ids = Array(calendar_integration_ids).map(&:to_i).uniq
      @timezone      = timezone.presence || 'America/Mexico_City'
      @slot_duration = slot_duration.to_i.positive? ? slot_duration.to_i : DEFAULT_DURATION
      @all_day       = working_hours == ALL_DAY
      @work_windows  = @all_day ? ALL_DAY_WINDOWS : build_work_windows(working_hours)
      @booking_calendars = booking_calendars.is_a?(Hash) ? booking_calendars : {}
    end

    ALL_DAY_WINDOWS = (0..6).index_with { { open: 0, close: 24 * 60 } }.freeze
    # Entre un horario ofrecido y el siguiente. Con citas cortas es la duración (como
    # siempre); con servicios largos, cada hora: una jornada de 16 h no puede empezar solo
    # a las 00:00 y a las 16:00.
    MAX_STEP = 60

    def step
      [@slot_duration, MAX_STEP].min
    end

    # `from:` permite anclar la búsqueda cerca de un día/hora pedido por el cliente
    # (negociación multi-turno); por defecto busca desde "ahora + 1h".
    def call(from: nil)
      return [] if @calendar_integration_ids.empty?

      integrations = UserCalendarIntegration.where(id: @calendar_integration_ids)
      return [] if integrations.empty?

      @unreadable = []
      @readable = []
      start_at = [Time.current + 1.hour, from].compact.max
      time_min = align_to_slot(start_at)
      time_max = business_days_from_now(start_at, DAYS_AHEAD)

      slots_by_resource = {}

      integrations.each do |integration|
        resources_for(integration).each do |res|
          # + la duración: un servicio largo que empieza al final del rango termina después.
          busy = fetch_busy_periods(integration, res[:read], time_min, time_max + @slot_duration.minutes)
          # nil = no se pudo leer la disponibilidad (token revocado/expirado, API caída):
          # NO ofrecemos horarios de esta agenda, porque tampoco podríamos crear la cita
          # después (ofrecer un hueco que luego falla obliga a escalar a un humano).
          next unreadable!(integration) if busy.nil?

          readable!(integration)

          key = [integration.id, res[:gcal]]
          slots_by_resource[key] = free_slots_for(integration, res[:gcal], busy, time_min, time_max)
        rescue StandardError => e
          Rails.logger.warn "[AvailabilitySlotService] ⚠️ Error en agenda ##{integration.id}/#{res[:gcal]}: #{e.message}"
        end
      end

      balance_slots(slots_by_resource)
    end

    # proyecto@solicitudes (pieza 5, F7) — rentas: los calendarios libres TODO el periodo
    # [desde, hasta). Google no acepta rangos de más de 90 días en freeBusy
    # («timeRangeTooLong», medido el 26/09/2026): se consulta en tramos.
    PERIOD_CHUNK = 60.days
    # Los calendarios públicos de Google (festivos, deportes): solo se leen, nunca se agenda en ellos.
    PUBLIC_CALENDAR = /@group\.v\.calendar\.google\.com\z/

    def free_for_period(desde, hasta)
      UserCalendarIntegration.where(id: @calendar_integration_ids).flat_map do |integration|
        resources_for(integration).filter_map do |res|
          next unless free_all_period?(integration, res[:read], desde, hasta)

          { slot: desde, end_time: hasta, calendar_integration_id: integration.id, google_calendar_id: res[:gcal],
            calendar_name: calendar_name_for(integration, res[:gcal]) || integration.user&.name, all_day: true }
        end
      end
    end

    # Verifica si un horario EXACTO propuesto por el cliente está libre (dentro del
    # horario laboral y sin choque) en alguna de las agendas. Devuelve el slot con la
    # agenda que lo tiene libre, o nil. Usado por la negociación multi-turno.
    def slot_for(requested_start)
      return nil if requested_start.blank? || @calendar_integration_ids.empty?

      @unreadable = []
      @readable = []
      aligned  = align_to_slot(requested_start)
      slot_end = aligned + @slot_duration.minutes
      return nil if aligned < Time.current
      return nil unless within_work_hours?(aligned, slot_end)

      UserCalendarIntegration.where(id: @calendar_integration_ids).each do |integration|
        resources_for(integration).each do |res|
          busy = fetch_busy_periods(integration, res[:read], aligned - 1.hour, slot_end + 1.hour)
          # nil = disponibilidad no legible (token muerto/API): no confirmamos aquí, para no
          # prometer una cita que luego no podríamos crear.
          next unreadable!(integration) if busy.nil?

          readable!(integration)
          next if overlaps_busy?(aligned, slot_end, busy)

          agent_name = integration.user&.name || 'Agente'
          return {
            slot:                    aligned,
            end_time:                slot_end,
            agent_name:              agent_name,
            calendar_name:           calendar_name_for(integration, res[:gcal]) || agent_name,
            calendar_integration_id: integration.id,
            google_calendar_id:      res[:gcal]
          }
        end
      end
      nil
    rescue StandardError => e
      Rails.logger.warn "[AvailabilitySlotService] ⚠️ slot_for falló: #{e.message}"
      nil
    end

    # ¿No se pudo leer NINGUNA agenda en la última consulta (call o slot_for)? Sirve para
    # distinguir «no hay espacio» de «no pude entrar al calendario» (Google desconectado, sin
    # permiso, API caída). `unreadable_users` = de quién no se pudo leer.
    def calendars_unreadable?
      @unreadable.present? && @readable.blank?
    end

    def unreadable_users
      UserCalendarIntegration.where(id: Array(@unreadable).uniq).includes(:user).filter_map { |i| i.user&.name }
    end

    # ¿Ese día se trabaja? Con el horario del canal si está activo; si no, lun–vie. Lo usa
    # el job para decir por qué no ofrece el día pedido: «no hay servicio» (día cerrado) no
    # es lo mismo que «ya no tengo espacios» (día abierto pero lleno).
    def working_day?(date)
      open_day?(date.in_time_zone(@timezone).noon)
    end

    private

    # Recursos agendables de una integración. Cada uno es { gcal:, read: } donde `gcal` es el
    # calendario donde se CREA la cita y `read` los calendarios cuya ocupación lo bloquea.
    # - Con calendarios configurados en el agente (booking_calendars): un recurso por calendario
    #   marcado (gcal == read == ese calendario). Marcado = se puede agendar ahí.
    # - Sin configurar (legado): un solo recurso, lee la unión de enabled_calendar_ids y crea en 'primary'.
    def resources_for(integration)
      configured = @booking_calendars[integration.id.to_s] || @booking_calendars[integration.id]
      configured = Array(configured).map(&:to_s).reject(&:blank?).uniq

      if configured.present?
        configured.map { |gcal| { gcal: gcal, read: [gcal] } }
      else
        [{ gcal: 'primary', read: integration.enabled_calendar_ids.presence || ['primary'] }]
      end
    end

    # Reparte los horarios ofrecidos entre los recursos (cuenta+calendario) para (a) no ofrecer
    # el mismo horario dos veces y (b) no sobrecargar a un solo recurso: agrupa por horario y,
    # en cada uno, elige el recurso con MENOS citas asignadas hasta ahora (desempate estable).
    # Devuelve los MAX_SLOTS horarios distintos más tempranos.
    def balance_slots(slots_by_resource)
      by_time = Hash.new { |h, k| h[k] = [] }
      slots_by_resource.each_value do |slots|
        slots.each { |s| by_time[s[:slot]] << s }
      end

      load = Hash.new(0)
      by_time.keys.sort.first(MAX_SLOTS).map do |time|
        chosen = by_time[time].min_by { |s| [load[resource_key(s)], resource_key(s).join('::')] }
        load[resource_key(chosen)] += 1
        chosen
      end
    end

    def resource_key(slot)
      [slot[:calendar_integration_id], slot[:google_calendar_id]]
    end

    # Devuelve los periodos ocupados, o `nil` si NO se pudo leer la disponibilidad
    # (token revocado/expirado, API caída, o Google reporta error por calendario).
    # Distinguir `nil` (no legible) de `[]` (legible y sin ocupación) es clave: quien
    # llama NO debe ofrecer horarios de una agenda cuya disponibilidad no pudo leerse,
    # porque tampoco podría crear la cita después.
    def free_all_period?(integration, calendar_ids, desde, hasta)
      inicio = desde
      while inicio < hasta
        fin = [inicio + PERIOD_CHUNK, hasta].min
        ocupado = fetch_busy_periods(integration, calendar_ids, inicio, fin)
        return false if ocupado.nil? || ocupado.any?

        inicio = fin
      end
      true
    end

    def fetch_busy_periods(integration, calendar_ids, time_min, time_max)
      calendar_ids = Array(calendar_ids).presence || ['primary']
      service   = GoogleCalendarService.new(integration)
      response  = service.free_busy(calendars: calendar_ids, time_min: time_min, time_max: time_max)
      calendars = response['calendars'] || {}

      # Google devuelve `errors` por calendario (no encontrado, sin permiso, etc.);
      # ante eso no podemos confiar en la disponibilidad → nil (no ofrecer).
      # 2026-12-17: salvo los calendarios públicos de Google (días festivos, deportes): esos a veces dan notFound y por
      # uno de ellos nadie ofrecía horarios; ahí nunca se crea una cita, así que se saltan.
      failed = calendars.select { |_id, c| c['errors'].present? }.keys
      return nil unless failed.all? { |id| id.to_s.match?(PUBLIC_CALENDAR) }

      Rails.logger.warn "[AvailabilitySlotService] integración ##{integration.id}: sin leer #{failed.join(', ')}" if failed.any?
      calendars.except(*failed).flat_map do |_cal_id, cal_data|
        (cal_data['busy'] || []).map do |busy|
          { start: Time.parse(busy['start']), end: Time.parse(busy['end']) }
        end
      end
    rescue StandardError => e
      Rails.logger.warn "[AvailabilitySlotService] ⚠️ free_busy falló para integración ##{integration.id}: #{e.message}"
      nil
    end

    def free_slots_for(integration, gcal, busy_periods, time_min, time_max)
      agent_name    = integration.user&.name || 'Agente'
      calendar_name = calendar_name_for(integration, gcal) || agent_name
      slots         = []
      current       = time_min

      while current < time_max
        slot_end = current + @slot_duration.minutes

        if within_work_hours?(current, slot_end) && !overlaps_busy?(current, slot_end, busy_periods)
          slots << {
            slot:                    current,
            end_time:                slot_end,
            agent_name:              agent_name,
            calendar_name:           calendar_name,
            calendar_integration_id: integration.id,
            google_calendar_id:      gcal
          }
          break if slots.size >= MAX_SLOTS
        end

        current += step.minutes
      end

      slots
    end

    # Nombre amigable del calendario de Google (p.ej. "Casa") para mostrarle al cliente.
    # Se resuelve desde calendarList y se memoiza por integración (1 llamada por agenda).
    # nil si no se pudo resolver → quien llama cae al nombre del agente.
    def calendar_name_for(integration, gcal)
      names = (@calendar_names ||= {})
      names[integration.id] ||= load_calendar_names(integration)
      names[integration.id][gcal.to_s]
    end

    def load_calendar_names(integration)
      agent_name = integration.user&.name.presence || 'Agente'
      GoogleCalendarService.new(integration).list_calendars.each_with_object({}) do |c, acc|
        # El calendario principal en Google se llama como el email del usuario; para el
        # cliente mostramos mejor el nombre del agente de Chatwoot. Los secundarios (Casa,
        # Consultorio Centro, etc.) conservan su nombre real.
        name           = c[:primary] ? agent_name : c[:summary]
        acc[c[:id].to_s] = name
        acc['primary']   = name if c[:primary] # el alias 'primary' apunta al principal
      end
    rescue StandardError => e
      Rails.logger.warn "[AvailabilitySlotService] ⚠️ no se pudieron leer nombres de calendarios de ##{integration.id}: #{e.message}"
      {}
    end

    def within_work_hours?(slot_start, slot_end)
      return true if @all_day # también el servicio que cruza la medianoche (18:00–00:00)

      local_start = slot_start.in_time_zone(@timezone)
      local_end   = slot_end.in_time_zone(@timezone)

      return default_work_hours?(local_start, local_end) if @work_windows.nil?

      window = @work_windows[local_start.wday]
      return false if window.blank?

      day_start = local_start.beginning_of_day
      start_min = ((local_start - day_start) / 60).round
      end_min   = ((local_end - day_start) / 60).round
      start_min >= window[:open] && end_min <= window[:close]
    end

    # Horario por defecto (sin working_hours del inbox): 9–18, lun–vie. En zona @timezone.
    def default_work_hours?(local_start, local_end)
      return false if local_start.saturday? || local_start.sunday?

      local_start.hour >= WORK_HOUR_START &&
        local_start.hour < WORK_HOUR_END &&
        (local_end.hour < WORK_HOUR_END || (local_end.hour == WORK_HOUR_END && local_end.min == 0))
    end

    # Normaliza los WorkingHour del inbox a { day_of_week => { open: min, close: min } }.
    # Los días cerrados (closed_all_day o sin registro) quedan ausentes → no disponibles.
    def build_work_windows(working_hours)
      records = working_hours.respond_to?(:to_a) ? working_hours.to_a : Array(working_hours)
      return nil if records.blank?

      records.each_with_object({}) do |wh, acc|
        next if wh.closed_all_day?

        acc[wh.day_of_week] = {
          open:  (wh.open_hour.to_i * 60) + wh.open_minutes.to_i,
          close: (wh.close_hour.to_i * 60) + wh.close_minutes.to_i
        }
      end
    end

    def unreadable!(integration)
      (@unreadable ||= []) << integration.id
      nil
    end

    def readable!(integration)
      (@readable ||= []) << integration.id
    end

    def overlaps_busy?(slot_start, slot_end, busy_periods)
      busy_periods.any? { |b| slot_start < b[:end] && slot_end > b[:start] }
    end

    # La rejilla de minutos donde caen los horarios: el máximo común divisor del paso y la hora.
    # Con el paso entero (antes) una cita de 45 min ofrecía 10:15 (el paso cuenta desde la
    # primera, 9:30) y al confirmarla slot_for la «alineaba» a 10:30: el horario ofrecido salía
    # «ya no está libre». Con 15, 30 y 60 min la rejilla es la misma que antes.
    def grid
      step.gcd(60)
    end

    def align_to_slot(time)
      remainder = time.min % grid
      return time.change(sec: 0) if remainder.zero?

      (time + (grid - remainder).minutes).change(sec: 0)
    end

    # Avanza el horizonte de búsqueda contando solo días ABIERTOS (según working_hours del
    # inbox, o lun–vie por defecto). Guard de 60 iteraciones por si todos los días están cerrados.
    def business_days_from_now(start_time, days)
      date  = start_time
      count = 0
      guard = 0
      while count < days && guard < 60
        date  += 1.day
        count += 1 if open_day?(date)
        guard += 1
      end
      date.end_of_day
    end

    def open_day?(time)
      local = time.in_time_zone(@timezone)
      return !(local.saturday? || local.sunday?) if @work_windows.nil?

      @work_windows[local.wday].present?
    end
  end
end
