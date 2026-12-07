# frozen_string_literal: true

# Plan-Agenda-Citas — ¿se puede agendar este horario con esta persona? Lo que revisa el motor y el filtro de los agentes.
#   Base: la persona atiende ese tipo; no se empalma con otra cita suya de Kontrolya.
#   Módulo «Agenda avanzada»: hace esos servicios, está en su horario (y no de vacaciones), anticipación mínima, hasta
#   cuántos días adelante, tiempo entre citas, tope por día, paso de los horarios y un recurso libre (cabina, sillón…).
#
#   Booking::Rules.new(type).check(user_id, starts_at, ends_at, services: [ids]) → nil (se puede) o el motivo
#   #resource_for(starts_at, ends_at) → el recurso libre (o nil si el tipo no usa recursos)
class Booking::Rules
  ACTIVE = %w[scheduled].freeze

  def initialize(type)
    @type = type
    @pro = type.account.capability?(:booking_pro)
  end

  attr_reader :type

  def pro? = @pro

  def check(user_id, starts_at, ends_at, services: [])
    return 'host' if @type.host_ids.any? && @type.host_ids.exclude?(user_id)
    return 'busy' if busy?(user_id, starts_at - buffer(:buffer_before), ends_at + buffer(:buffer_after))
    return unless @pro

    pro_reason(user_id, starts_at, ends_at, services)
  end

  def resource_for(starts_at, ends_at)
    ids = @type.resource_ids
    return if !@pro || ids.blank?

    taken = CaseMeeting.where(account_id: @type.account_id, booking_resource_id: ids, status: ACTIVE)
                       .where('starts_at < ? AND ends_at > ?', ends_at, starts_at).pluck(:booking_resource_id)
    BookingResource.active.where(account_id: @type.account_id, id: ids - taken).order(:id).first
  end

  private

  def pro_reason(user_id, starts_at, ends_at, services)
    return 'service' unless does?(user_id, services)

    time_reason(starts_at) || place_reason(user_id, starts_at, ends_at)
  end

  # Anticipación, hasta cuántos días y el paso de los horarios.
  def time_reason(starts_at)
    return 'notice' if starts_at < Time.current + @type.rule(:min_notice_minutes).to_i.minutes
    return 'too_far' if @type.rule(:max_days_ahead) && starts_at > Time.current + @type.rule(:max_days_ahead).days

    'step' if step_off?(starts_at)
  end

  # Su horario, su tope del día y un recurso libre.
  def place_reason(user_id, starts_at, ends_at)
    return 'schedule' unless in_schedule?(user_id, starts_at, ends_at)
    return 'day_full' if day_full?(user_id, starts_at)

    'resource' if @type.resource_ids.present? && resource_for(starts_at, ends_at).nil?
  end

  def buffer(key) = @pro ? @type.rule(key).to_i.minutes : 0

  def busy?(user_id, from, to)
    CaseMeeting.where(account_id: @type.account_id, organizer_id: user_id, status: ACTIVE).exists?(['starts_at < ? AND ends_at > ?', to, from])
  end

  def does?(user_id, services)
    host = @type.appointment_type_hosts.find { |h| h.user_id == user_id }
    host.nil? || host.does?(services)
  end

  def step_off?(starts_at)
    step = @type.rule(:slot_step_minutes).to_i
    step.positive? && ((starts_at.hour * 60) + starts_at.min) % step != 0
  end

  # Con horario propio (Agenda avanzada › Horarios del equipo), dentro de uno de sus tramos de ese día.
  def in_schedule?(user_id, starts_at, ends_at)
    schedule = BookingSchedule.find_by(account_id: @type.account_id, user_id: user_id)
    return true unless schedule

    local = starts_at.in_time_zone(Booking::Engine.zone(@type.account))
    finish = ends_at.in_time_zone(local.time_zone).strftime('%H:%M')
    schedule.ranges_on(local.to_date).any? { |(open, close)| local.strftime('%H:%M') >= open && finish <= close }
  end

  def day_full?(user_id, starts_at)
    max = @type.rule(:max_per_day).to_i
    return false unless max.positive?

    day = starts_at.in_time_zone(Booking::Engine.zone(@type.account)).all_day
    CaseMeeting.where(account_id: @type.account_id, organizer_id: user_id, appointment_type_id: @type.id, status: ACTIVE,
                      starts_at: day).count >= max
  end
end
