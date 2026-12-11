# frozen_string_literal: true

# Plan-Agenda-Citas (Agenda avanzada) — reportes de las citas con tipo de los últimos N días y las agendadas de los
# próximos 7: por persona (citas, horas,
# ocupación contra su horario, faltas), por tipo, de dónde salieron (agente, página de reservas, Dali, Agenda) y anticipos.
#
#   Booking::Report.new(account, days: 30).call
class Booking::Report
  def initialize(account, days: 30)
    @account = account
    @range = days.days.ago.beginning_of_day..7.days.from_now.end_of_day
    @days = days
  end

  def call
    rows = CaseMeeting.where(account_id: @account.id, starts_at: @range).where.not(appointment_type_id: nil).to_a
    { total: rows.size, by_person: by_person(rows), by_type: by_type(rows), by_source: rows.group_by(&:booking_source).transform_values(&:size),
      no_show: rows.count(&:no_show?), cancelled: rows.count(&:cancelled?), deposits_pending: rows.count { |m| m.deposit_status == 'pending' },
      pending: pending }
  end

  private

  # Lo que falta marcar en las próximas: anticipo por pagar o confirmación por recibir.
  def pending
    CaseMeeting.where(account_id: @account.id, status: :scheduled, starts_at: Time.current..)
               .where("deposit_status = 'pending' OR confirmation_status = 'pending'").includes(:appointment_type).order(:starts_at).limit(50)
               .map { |m| pending_row(m) }
  end

  def pending_row(meeting)
    { id: meeting.id, title: meeting.title, starts_at: meeting.starts_at, type: meeting.appointment_type&.name,
      deposit_status: meeting.deposit_status, deposit_amount: meeting.deposit_amount&.to_f, confirmation_status: meeting.confirmation_status }
  end

  def by_person(rows)
    users = User.where(id: rows.map(&:organizer_id).uniq).pluck(:id, :name).to_h
    list = rows.group_by(&:organizer_id).map { |id, group| person_row(id, users[id], group) }
    list.sort_by { |row| -row[:meetings] }
  end

  def person_row(id, name, list)
    done = list.reject(&:cancelled?)
    hours = (done.sum { |m| m.ends_at - m.starts_at } / 3600.0).round(1)
    { user_id: id, name: name, meetings: done.size, hours: hours, no_show: list.count(&:no_show?), occupancy: occupancy(id, hours) }
  end

  # Horas con cita contra las horas de su horario (Agenda avanzada › Horarios del equipo) en el periodo.
  def occupancy(user_id, hours)
    schedule = BookingSchedule.find_by(account_id: @account.id, user_id: user_id)
    return unless schedule

    available = (@range.first.to_date..@range.last.to_date).sum do |date|
      schedule.ranges_on(date).sum { |(open, close)| (Time.zone.parse(close) - Time.zone.parse(open)) / 3600.0 }
    end
    available.positive? ? ((hours / available) * 100).round : nil
  end

  def by_type(rows)
    names = AppointmentType.where(id: rows.map(&:appointment_type_id).uniq).pluck(:id, :name).to_h
    rows.group_by(&:appointment_type_id).map do |id, list|
      { appointment_type_id: id, name: names[id], meetings: list.size, no_show: list.count(&:no_show?), cancelled: list.count(&:cancelled?) }
    end
  end
end
