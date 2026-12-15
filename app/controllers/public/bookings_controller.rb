# frozen_string_literal: true

# Plan-Agenda-Citas (módulo Agenda avanzada) — la página pública de reservas de un tipo de cita, sin usuario:
#   GET  /reservar/:token?services[]=&user_id=&month=YYYY-MM&date=YYYY-MM-DD
#        servicios, con quién (si el tipo deja elegir), el calendario del mes con los días que tienen lugar y las horas
#        libres del día elegido (2026-12-09: como Calendly; antes, una lista de 9 horarios)
#   POST /reservar/:token                                  { starts_at, services[], user_id, name, phone, email } → reserva
#   POST /reservar/:token/espera                           { name, phone, email, from_date } → lista de espera
# Solo con el módulo prendido y el tipo marcado «Sale en la página de reservas».
# ?r=<token> (2026-12-15): viene del botón «Agendar mi cita» de un correo de campaña (TrackingCampaigns::EmailChoices):
# sus datos ya van llenos, la cita es de ese contacto y la campaña la cuenta como cita.
class Public::BookingsController < PublicController
  layout 'public_document'

  before_action :set_type
  before_action :set_campaign_tracking
  helper_method :last_month # el calendario no pasa de «Hasta cuántos días adelante»
  around_action :use_account_locale
  # Tipo que no es público, inactivo o sin el módulo: un aviso claro en vez de un error (2026-12-09).
  rescue_from ActiveRecord::RecordNotFound do
    locale = AppointmentType.find_by(public_token: params[:token].to_s)&.account&.locale.presence || 'es'
    I18n.with_locale(locale) { render :unavailable, status: :not_found }
  end

  def show
    load_slots
  end

  def create
    contact = @campaign_tracking ? campaign_contact : public_contact
    return fail_with(I18n.t('booking.public.name')) unless contact

    @meeting = engine.book(starts_at: Time.zone.parse(params[:starts_at].to_s), contact: contact, services: services,
                           user_id: chosen_user, source: 'public')
    TrackingCampaigns::EmailChoiceAnswers.booked!(@campaign_tracking, @meeting) if @campaign_tracking
    render :show
  rescue Booking::Engine::Unavailable, ArgumentError
    fail_with(I18n.t('booking.public.taken'))
  end

  def waitlist
    contact = public_contact
    Booking::Waitlist.new(@type).add(contact, from_date: (Date.parse(params[:from_date].to_s) rescue nil), user_id: chosen_user) if contact # rubocop:disable Style/RescueModifier
    @waiting = contact.present?
    load_slots
    render :show
  end

  private

  def set_type
    @type = AppointmentType.active.includes(:account, :hosts).find_by!(public_token: params[:token].to_s, public: true)
    @account = @type.account
    raise ActiveRecord::RecordNotFound unless @account.capability?(:booking_pro)

    @zone = Booking::Engine.zone(@account)
  end

  def engine = @engine ||= Booking::Engine.new(@type)

  # El seguimiento de la campaña del botón del correo (solo de esta cuenta).
  def set_campaign_tracking
    tracking = TrackingCampaigns::EmailChoices.read(params[:r]) if params[:r].present?
    @campaign_tracking = tracking if tracking&.account_id == @account.id && tracking.contact
  end

  # El contacto del correo; si no tenía teléfono, el que escribió.
  def campaign_contact
    contact = @campaign_tracking.contact
    TrackingCampaigns::EmailChoiceAnswers.save_phone(contact, params[:phone]) if params[:phone].present?
    contact
  end

  # Por su teléfono o correo (Surveys::PublicContact); si no existe, se da de alta.
  def public_contact
    contact = Surveys::PublicContact.new(@account).find_or_create(name: params[:name], reach: params[:phone].presence || params[:email])
    contact&.update(email: params[:email].strip.downcase) if params[:email].present? && contact&.email.blank?
    contact
  end

  def services = Array(params[:services]).map(&:to_i) & @type.catalog_item_ids

  def chosen_user = @type.customer_chooses ? params[:user_id].presence&.to_i : nil

  MONTH_LIMIT = 1500 # horarios de un mes como máximo (de todas las personas)

  # El mes que se ve (?month=, o el del día elegido, o el actual), sus días con lugar y las horas del día elegido (o el
  # primero con lugar). Mismas reglas que siempre (Booking::Engine).
  def load_slots
    @services = CatalogItem.where(account_id: @account.id, id: @type.catalog_item_ids).order(:name)
    @month = shown_month
    @days = month_slots.group_by { |slot| slot[:starts_at].in_time_zone(@zone).to_date }
    @date = picked_date
    @slots = @days[@date] || []
  end

  # Los horarios libres del mes que se ve, sin pasar de «Hasta cuántos días adelante» desde hoy.
  def month_slots
    first = [@month.in_time_zone(@zone), Time.current].max
    last = [@month.end_of_month, @zone.today + max_days.days].min.in_time_zone(@zone).end_of_day
    return [] unless first < last

    engine.slots(from: first, services: services, user_id: chosen_user, limit: MONTH_LIMIT, till: last)
          .select { |slot| slot[:starts_at] <= last }
  end

  def shown_month
    asked = (Date.strptime(params[:month].to_s, '%Y-%m') rescue nil) || (Date.parse(params[:date].to_s) rescue nil) # rubocop:disable Style/RescueModifier
    month = (asked || @zone.today).beginning_of_month
    month.clamp(@zone.today.beginning_of_month, last_month)
  end

  # Hasta dónde se puede reservar («Hasta cuántos días adelante»).
  def max_days = (@type.rule(:max_days_ahead).presence || Booking::Engine::DEFAULT_DAYS).to_i.clamp(1, 120)
  def last_month = (@zone.today + max_days.days).beginning_of_month

  def picked_date
    asked = (Date.parse(params[:date].to_s) rescue nil) # rubocop:disable Style/RescueModifier
    @days.key?(asked) ? asked : @days.keys.min
  end

  def fail_with(message)
    @error = message
    load_slots
    render :show
  end

  def use_account_locale(&)
    I18n.with_locale(@account&.locale.presence || I18n.default_locale, &)
  end
end
