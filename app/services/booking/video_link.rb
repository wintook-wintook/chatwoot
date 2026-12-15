# frozen_string_literal: true

# Plan-Agenda-Citas — la liga de la videollamada de una cita con tipo (2026-12-15). Antes, toda cita que se espejaba en
# Google llevaba Meet (también las presenciales) y la liga solo le llegaba al cliente si tenía correo (la invitación de
# Google). Ahora:
#   · Meet solo en los tipos de videollamada con «Generar una liga de Google Meet» (rules.video_link = meet, de inicio);
#     las citas sin tipo (las de la Agenda a mano) siguen como siempre.
#   · «Usar siempre la misma liga» (fixed): la de Zoom, Teams… va en la cita. También es el respaldo si quien atiende no
#     tiene Google conectado.
#   · La liga se pide al agendar (no en el job de después), para que vaya en la confirmación (agente, campaña, página de
#     reservas, Dali) y en los recordatorios. Si Google no la da en ese momento, la cita queda igual y al cliente le llega
#     un mensaje con la liga en cuanto el espejo la tenga (Cases::MeetingSyncJob → .sent_later).
#
#   Booking::VideoLink.meet?(meeting)     → ¿el evento de Google lleva Meet? (Cases::Meetings::GoogleMirrorService)
#   Booking::VideoLink.prepare!(meeting)  → al agendar (Booking::AfterBooking)
#   Booking::VideoLink.url(meeting)       → la liga, o nil
#   Booking::VideoLink.line(meeting)      → «Entra aquí a tu videollamada: …» / «En un momento te mando la liga…» / nil
module Booking::VideoLink
  PENDING = 'booking_video_link_pending:%d'

  module_function

  def video?(meeting) = meeting&.appointment_type&.modality == 'video'

  def meet?(meeting)
    type = meeting.appointment_type
    type ? type.video_link == 'meet' : true
  end

  def url(meeting) = video?(meeting) ? meeting.meeting_url.presence : nil

  # Al agendar: la liga fija, o la de Meet ya mismo (si quien atiende tiene Google); si no sale, la de respaldo o pendiente.
  def prepare!(meeting)
    type = meeting.appointment_type
    return unless type&.video_link

    mirror(meeting) if type.video_link == 'meet'
    meeting.reload
    fallback(meeting, type) if meeting.meeting_url.blank?
  end

  # Sin liga todavía: la fija (o de respaldo); si no, «en un momento» cuando el espejo de Google la va a traer.
  def fallback(meeting, type)
    return fixed!(meeting, type.video_url) if type.video_url

    pending!(meeting) if type.video_link == 'meet' && meet_possible?(meeting)
  end

  def mirror(meeting)
    Cases::Meetings::GoogleMirrorService.new(meeting).create
  rescue StandardError => e
    Rails.logger.warn("[Booking::VideoLink] cita #{meeting.id}: #{e.message}")
  end

  def fixed!(meeting, link)
    meeting.update_columns(meeting_url: link, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Quien atiende tiene Google: la liga llegará con el espejo (si no, no hay de dónde sacarla).
  def meet_possible?(meeting)
    meeting.account.feature_enabled?('google_calendar') &&
      UserCalendarIntegration.exists?(account_id: meeting.account_id, user_id: meeting.organizer_id)
  end

  # En Redis (lo leen el web y Sidekiq; el caché de Rails es de cada proceso).
  def pending!(meeting) = Redis::Alfred.setex(format(PENDING, meeting.id), '1', 30.days.to_i)

  def pending?(meeting) = Redis::Alfred.get(format(PENDING, meeting.id)).present?

  # Lo que se le dice al cliente de la liga (confirmación y recordatorios).
  def line(meeting)
    return nil unless video?(meeting)

    link = url(meeting)
    return I18n.t('booking.video.line', url: link, locale: locale(meeting)) if link

    pending?(meeting) ? I18n.t('booking.video.pending', locale: locale(meeting)) : nil
  end

  # La confirmación del agente (Motor2::Skills::Appointments#book): con la liga, para que la diga tal cual.
  def for_agent(result, meeting)
    extra = line(meeting)
    return result unless extra

    result.merge(videollamada: extra, nota: "#{result[:nota]} Incluye tal cual lo de «videollamada» (su liga).".strip)
  end

  def with_line(text, meeting)
    extra = line(meeting)
    extra && text.present? && text.exclude?(url(meeting).to_s.presence || extra) ? "#{text}\n\n#{extra}" : text
  end

  # El espejo ya la tiene y al cliente se le dijo «en un momento»: se le manda por su canal.
  def sent_later(meeting)
    return unless meeting && pending?(meeting) && url(meeting)

    Redis::Alfred.delete(format(PENDING, meeting.id))
    return unless meeting.contact && meeting.starts_at > Time.current

    text = I18n.t('booking.video.later', when: Booking::Format.when(meeting), url: url(meeting), locale: locale(meeting))
    Booking::Notify.new(meeting).deliver(text)
  end

  def locale(meeting) = meeting.account.locale.presence || I18n.default_locale
end
