# frozen_string_literal: true

# Plan-Agenda-Citas — la cita en palabras («martes 9 de diciembre, 10:30») y la liga de reservas de su tipo.
module Booking::Format
  DAYS = %w[domingo lunes martes miércoles jueves viernes sábado].freeze
  MONTHS = %w[enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre].freeze

  module_function

  def when(meeting) = time(meeting.starts_at.in_time_zone(Booking::Engine.zone(meeting.account)))

  def time(at) = "#{DAYS[at.wday]} #{at.day} de #{MONTHS[at.month - 1]}, #{at.strftime('%H:%M')}"

  def public_url(type) = "#{ENV.fetch('FRONTEND_URL', '')}#{type.public_path}"
end
