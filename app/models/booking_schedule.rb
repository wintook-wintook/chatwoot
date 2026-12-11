# frozen_string_literal: true

# Plan-Agenda-Citas (módulo Agenda avanzada) — el horario de una persona (o recurso):
#   weekly      { '1' => [['09:00', '14:00'], ['16:00', '19:00']], … }   1 = lunes … 7 = domingo; sin día = no trabaja
#   exceptions  [{ 'from' => '2026-12-24', 'to' => '2026-12-26', 'note' => 'Vacaciones' },
#                { 'from' => '2026-12-31', 'to' => '2026-12-31', 'hours' => [['09:00', '13:00']] }]
class BookingSchedule < ApplicationRecord
  TIME = /\A([01]\d|2[0-3]):[0-5]\d\z/

  belongs_to :account
  belongs_to :user, optional: true

  before_validation :normalize

  # Los tramos de ese día (en la zona de la cuenta), o [] si no trabaja o está de vacaciones.
  def ranges_on(date)
    exception = exceptions.find { |e| date.between?(Date.parse(e['from']), Date.parse(e['to'])) }
    return Array(exception['hours']) if exception

    Array(weekly[date.cwday.to_s])
  rescue Date::Error
    []
  end

  private

  def normalize
    self.weekly = weekly.to_h.each_with_object({}) do |(day, ranges), out|
      next unless (1..7).cover?(day.to_i)

      list = clean_ranges(ranges)
      out[day.to_i.to_s] = list if list.any?
    end
    self.exceptions = Array(exceptions).filter_map { |e| clean_exception(e.to_h.stringify_keys) }.first(60)
  end

  def clean_ranges(ranges) = Array(ranges).filter_map { |r| r if Array(r).size == 2 && r.all? { |t| t.to_s.match?(TIME) } && r[0] < r[1] }

  def clean_exception(row)
    from = Date.parse(row['from'].to_s)
    to = row['to'].present? ? Date.parse(row['to'].to_s) : from
    { 'from' => from.iso8601, 'to' => [to, from].max.iso8601, 'note' => row['note'].to_s.first(80).presence,
      'hours' => (clean_ranges(row['hours']).presence if row['hours']) }.compact
  rescue Date::Error
    nil
  end
end
