# frozen_string_literal: true

# Plan-Agenda-Citas — el motor de agenda de un tipo de cita: horarios libres y agendar, con las mismas reglas para los
# agentes (Booking::SlotFilter), Dali, la Agenda y la página pública de reservas.
#   · Quien tiene Google conectado: sus horarios salen de su calendario (AvailabilitySlotService, como hoy).
#   · Quien no: de su horario (Agenda avanzada) o del horario de atención (L–V 9 a 18), menos sus citas de Kontrolya.
#   · Reparto: el primero libre · por turnos (el que lleva menos citas, con su peso) · persona fija; o con quien eligió el
#     cliente (si el tipo lo deja).
#
#   engine = Booking::Engine.new(type)
#   engine.slots(from: Time.current, services: [ids], user_id: nil, limit: 6) → [{ starts_at:, ends_at:, user_id:, user_name: }]
#   engine.book(starts_at:, contact:, services: [], user_id: nil, source: 'agenda', notes: nil) → CaseMeeting
#     (lanza Booking::Engine::Unavailable si ese horario ya no se puede)
class Booking::Engine
  class Unavailable < StandardError; end

  DEFAULT_HOURS = [%w[09:00 18:00]].freeze
  DEFAULT_DAYS = 14
  MIN_NOTICE = 60.minutes

  # La hora del negocio: la de una bandeja con zona elegida. Las que siguen en UTC (nadie la eligió) no cuentan, como en
  # las campañas (TrackingCampaigns::Zone): con UTC, «martes a las 9» quedaba a las 3 de la mañana (2026-12-18).
  def self.zone(account)
    name = Inbox.where(account_id: account.id).where.not(timezone: [nil, *TrackingCampaigns::Zone::UNSET])
                .order(:id).pick(:timezone)
    ActiveSupport::TimeZone[name.to_s] || ActiveSupport::TimeZone[TrackingCampaigns::Zone::DEFAULT]
  end

  def initialize(type)
    @type = type
    @account = type.account
    @rules = Booking::Rules.new(type)
    @zone = self.class.zone(@account)
  end

  # till: modo calendario (la página de reservas pinta un mes): de quien tiene Google se toma su horario y se le quita
  # lo ocupado en Google de todo el rango en una sola consulta, en vez de pedir lotes de 5 horarios.
  def slots(from: Time.current, services: [], user_id: nil, limit: 6, till: nil)
    minutes = @type.minutes_for(services)
    found = hosts(user_id).flat_map { |user| host_slots(user, from, minutes, services, till) }
    pick(found, limit)
  end

  # options: services ([ids]), user_id (con quién), source (agenda · dali · public · agent), notes
  def book(starts_at:, contact:, **options)
    services = Array(options[:services])
    starts_at = starts_at.in_time_zone(@zone)
    ends_at = starts_at + @type.minutes_for(services).minutes
    user = free_host(starts_at, ends_at, services, options[:user_id]) || raise(Unavailable, 'Ese horario ya no está libre.')
    create(user, contact, { starts_at: starts_at, ends_at: ends_at }, options.merge(services: services))
  end

  # Para los agentes: la cita lleva su tipo, de dónde salió, su recurso, su anticipo y si pide confirmar.
  def extras(starts_at, ends_at, source:)
    resource = @rules.resource_for(starts_at, ends_at)
    deposit = deposit_amount
    { appointment_type_id: @type.id, booking_source: source, booking_resource_id: resource&.id,
      deposit_status: (deposit ? 'pending' : nil), deposit_amount: deposit,
      confirmation_status: (@rules.pro? && @type.rule(:confirm) ? 'pending' : nil),
      location: @type.location.presence, is_visit: @type.modality == 'on_site' }.compact
  end

  private

  # Quién puede atender: la persona que eligió el cliente (si el tipo lo deja), la fija o todas las del tipo.
  def hosts(user_id)
    users = @type.hosts.to_a
    return users.select { |u| u.id == user_id } if user_id

    @type.assignment == 'fixed' ? users.first(1) : users
  end

  def host_slots(user, from, minutes, services, till = nil)
    candidates(user, from, minutes, till).filter_map do |start|
      finish = start + minutes.minutes
      next if @rules.check(user.id, start, finish, services: services)

      { starts_at: start, ends_at: finish, user_id: user.id, user_name: user.name }
    end
  end

  # Los inicios posibles de esa persona: de Google si lo tiene; si no, de su horario.
  def candidates(user, from, minutes, till = nil)
    integration = UserCalendarIntegration.find_by(account_id: @account.id, user_id: user.id)
    return google_starts(integration, from, minutes) if integration && till.nil?

    starts = schedule_starts(user, from, minutes)
    return starts unless integration

    calendar_starts(integration, starts.select { |s| s <= till }, from, till, minutes)
  end

  # Modo calendario con Google: su horario menos lo ocupado en Google de todo el rango (una consulta). Sin poder leerlo,
  # nada (igual que google_starts: no se ofrece lo que luego no se podría agendar).
  def calendar_starts(integration, starts, from, till, minutes)
    busy = google_busy(integration, from, till + minutes.minutes)
    return [] if busy.nil?

    starts.reject { |s| busy.any? { |b| s < b[:end] && s + minutes.minutes > b[:start] } }
  end

  def busy_range(busy) = { start: Time.zone.parse(busy['start']), end: Time.zone.parse(busy['end']) }

  # 2026-12-17: los calendarios públicos de Google (días festivos, deportes: «…@group.v.calendar.google.com») a veces
  # no se dejan leer (notFound) y por uno de ellos la página de reservas se quedaba sin ningún horario. Esos se saltan
  # (ahí nunca se crea una cita); si el que falla es uno de la persona, nada, como siempre.
  PUBLIC_CALENDAR = ContactTrackings::AvailabilitySlotService::PUBLIC_CALENDAR

  def google_busy(integration, from, till)
    found = google_calendars(integration, from, till)
    return nil if found.nil?

    failed = found.select { |_id, c| c['errors'].present? }.keys
    return nil unless failed.all? { |id| id.to_s.match?(PUBLIC_CALENDAR) }

    warn_unread(integration, failed)
    found.except(*failed).values.flat_map { |c| Array(c['busy']).map { |b| busy_range(b) } }
  end

  def warn_unread(integration, ids)
    Rails.logger.warn("[Booking::Engine] Google de #{integration.user_id}: sin leer #{ids.join(', ')}") if ids.any?
  end

  def google_calendars(integration, from, till)
    calendars = integration.enabled_calendar_ids.presence || ['primary']
    GoogleCalendarService.new(integration).free_busy(calendars: calendars, time_min: from, time_max: till)['calendars'] || {}
  rescue StandardError => e
    Rails.logger.warn("[Booking::Engine] Google de #{integration.user_id}: #{e.message}")
    nil
  end

  def google_starts(integration, from, minutes)
    service = ContactTrackings::AvailabilitySlotService.new(calendar_integration_ids: [integration.id], timezone: @zone.tzinfo.name,
                                                            slot_duration: minutes)
    starts = []
    cursor = from
    4.times do
      batch = service.call(from: cursor)
      break if batch.empty?

      starts.concat(batch.pluck(:slot))
      cursor = batch.last[:slot] + 1.minute
    end
    starts.uniq
  rescue StandardError => e
    Rails.logger.warn("[Booking::Engine] Google de #{integration.user_id}: #{e.message}")
    []
  end

  def schedule_starts(user, from, minutes)
    schedule = BookingSchedule.find_by(account_id: @account.id, user_id: user.id) if @rules.pro?
    step = (@type.rule(:slot_step_minutes).presence || [minutes, 30].min).to_i.clamp(5, 240)
    first = [from, Time.current + MIN_NOTICE].max.in_time_zone(@zone)
    days = (@type.rule(:max_days_ahead).presence || DEFAULT_DAYS).to_i.clamp(1, 120)
    (0..days).flat_map { |n| day_starts(first.to_date + n, schedule, step, minutes) }.select { |s| s >= first }
  end

  def day_starts(date, schedule, step, minutes)
    ranges = schedule ? schedule.ranges_on(date) : default_ranges(date)
    ranges.flat_map do |(open, close)|
      start = @zone.parse("#{date} #{open}")
      finish = @zone.parse("#{date} #{close}")
      starts = []
      while start + minutes.minutes <= finish
        starts << start
        start += step.minutes
      end
      starts
    end
  end

  def default_ranges(date) = date.cwday <= 5 ? DEFAULT_HOURS : []

  # Uno por horario (el que toca según el reparto), en orden.
  def pick(found, limit)
    by_time = found.group_by { |s| s[:starts_at] }.sort_by(&:first)
    by_time.map { |_start, options| choose(options) }.first(limit)
  end

  def choose(options)
    return options.first if options.size == 1 || @type.assignment != 'round_robin'

    loads = load_by_user(options.pluck(:user_id))
    options.min_by { |o| loads[o[:user_id]].to_f / weight(o[:user_id]) }
  end

  def load_by_user(user_ids)
    CaseMeeting.where(account_id: @account.id, organizer_id: user_ids, appointment_type_id: @type.id, status: Booking::Rules::ACTIVE,
                      starts_at: 30.days.ago..30.days.from_now).group(:organizer_id).count
  end

  def weight(user_id) = [@type.appointment_type_hosts.find { |h| h.user_id == user_id }&.weight.to_i, 1].max

  def free_host(starts_at, ends_at, services, user_id)
    options = hosts(user_id).filter_map do |user|
      next if @rules.check(user.id, starts_at, ends_at, services: services)

      { starts_at: starts_at, ends_at: ends_at, user_id: user.id }
    end
    pick = options.any? ? choose(options) : nil
    pick && @account.users.find(pick[:user_id])
  end

  def create(user, contact, times, options)
    meeting = AgendaItems::Creator.new(account: @account, user: user, organizer: user,
                                       client: { contact: contact, organization: contact&.organization },
                                       attrs: meeting_attrs(contact, options).merge(times)).call
    meeting.update_columns(extras(times[:starts_at], times[:ends_at], source: options[:source] || 'agenda')) # rubocop:disable Rails/SkipsModelValidations
    Booking::AfterBooking.new(meeting).call
    meeting
  end

  def meeting_attrs(contact, options)
    names = CatalogItem.where(account_id: @account.id, id: options[:services]).pluck(:name)
    { title: [@type.name, contact&.name].compact.join(' · ').first(255), attendee_emails: [contact&.email].compact_blank,
      description: [names.join(', ').presence, options[:notes]].compact.join("\n") }
  end

  def deposit_amount
    return unless @rules.pro? && @type.deposit?

    dep = @type.deposit
    return dep['value'].to_f if dep['mode'] == 'amount'

    base = CatalogItem.where(account_id: @account.id, id: @type.catalog_item_ids).sum(:price).to_f
    (base * dep['value'].to_f / 100).round(2) if base.positive?
  end
end
