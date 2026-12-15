# frozen_string_literal: true

# Plan-Agenda-Citas — un tipo de cita de la cuenta (Agenda › Tipos de cita): lo que usan los agentes, Dali, la Agenda y
# la página de reservas para agendar con las mismas reglas (Booking::Engine).
#
#   duration_mode  fixed (minutes) · services (la suma de la duración de los servicios del catálogo que pidió)
#   modality       in_person (en sucursal) · call · video · on_site (a domicilio)
#   assignment     any (el primero libre) · round_robin (por turnos, con peso) · fixed (la primera persona)
#   customer_chooses  el cliente puede elegir con quién (si no, lo asigna el tipo)
#   reminder       { on, hours_before }
#   Módulo «Agenda avanzada» (booking_pro):
#   rules          { buffer_before, buffer_after, min_notice_minutes, max_days_ahead, max_per_day, slot_step_minutes,
#                    confirm (pedir confirmar un día antes), no_show_offer (ofrecer otra fecha si faltó) }
#   deposit        { on, mode: amount|percent, value, payment_url, instructions, hold_hours (cancelar si no paga) }
#   resource_ids   cabinas, sillones… que necesita (no se empalman)
#   public         sale en la página pública de reservas (/reservar/:public_token)
#   rules.video_link / video_url (2026-12-15, solo modalidad video): meet (una liga de Google Meet por cita, de inicio) o
#                  fixed (siempre la misma liga: Zoom, Teams…). Las demás modalidades ya no llevan Meet (Booking::VideoLink).
class AppointmentType < ApplicationRecord
  MODALITIES = %w[in_person call video on_site].freeze
  ASSIGNMENTS = %w[any round_robin fixed].freeze
  DURATION_MODES = %w[fixed services].freeze
  RULE_KEYS = %w[buffer_before buffer_after min_notice_minutes max_days_ahead max_per_day slot_step_minutes].freeze

  belongs_to :account
  has_many :appointment_type_hosts, dependent: :destroy
  has_many :hosts, through: :appointment_type_hosts, source: :user
  has_many :case_meetings, dependent: :nullify

  validates :name, presence: true, length: { maximum: 120 }
  validates :modality, inclusion: { in: MODALITIES }
  validates :assignment, inclusion: { in: ASSIGNMENTS }
  validates :duration_mode, inclusion: { in: DURATION_MODES }
  validates :minutes, numericality: { greater_than: 0, less_than_or_equal_to: 24 * 60 }

  before_validation :normalize
  before_create { self.public_token ||= SecureRandom.base58(16) }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :name) }

  def rule(key) = rules.to_h[key.to_s]

  def deposit? = deposit.to_h['on'] == true

  def host_ids = appointment_type_hosts.map(&:user_id)

  # Los minutos de la cita con esos servicios (o los fijos).
  def minutes_for(catalog_item_ids = [])
    return minutes unless duration_mode == 'services' && catalog_item_ids.present?

    total = CatalogItem.where(account_id: account_id, id: catalog_item_ids).sum(:duration_minutes).to_i
    total.positive? ? total : minutes
  end

  def public_path = "/reservar/#{public_token}"

  VIDEO_LINKS = %w[meet fixed].freeze

  # Videollamada: cómo sale su liga (meet de inicio); nil si no es videollamada.
  def video_link = modality == 'video' ? rule(:video_link).presence_in(VIDEO_LINKS) || 'meet' : nil

  # La liga fija (o la de respaldo si quien atiende no tiene Google). Los de antes la tenían en «Lugar o liga».
  def video_url
    return nil unless modality == 'video'

    rule(:video_url).presence || (location if location.to_s.match?(%r{\Ahttps?://\S+\z}))
  end

  private

  def normalize
    self.name = name.to_s.squish
    self.catalog_item_ids = ids(catalog_item_ids)
    self.resource_ids = ids(resource_ids)
    self.reminder = clean_reminder
    self.rules = clean_rules
    self.deposit = clean_deposit
  end

  def ids(list) = Array(list).map(&:to_i).select(&:positive?).uniq

  def clean_video(raw)
    url = raw['video_url'].to_s.strip.first(500)
    { 'video_link' => raw['video_link'].to_s.presence_in(VIDEO_LINKS),
      'video_url' => (url if url.match?(%r{\Ahttps?://\S+\z})) }.compact
  end

  def clean_reminder
    raw = reminder.to_h
    { 'on' => raw['on'].to_s != 'false', 'hours_before' => (raw['hours_before'].presence || 24).to_i.clamp(1, 168) }
  end

  def clean_rules
    raw = rules.to_h.stringify_keys
    numbers = RULE_KEYS.index_with { |key| raw[key].presence&.to_i }.compact.transform_values { |v| v.clamp(0, 100_000) }
    numbers.merge('confirm' => raw['confirm'].to_s == 'true' || raw['confirm'] == true,
                  'no_show_offer' => raw['no_show_offer'].to_s == 'true' || raw['no_show_offer'] == true)
           .merge(clean_video(raw))
  end

  def clean_deposit
    raw = deposit.to_h.stringify_keys
    return { 'on' => false } unless raw['on'].to_s == 'true' || raw['on'] == true

    { 'on' => true, 'mode' => raw['mode'].to_s.presence_in(%w[amount percent]) || 'amount', 'value' => raw['value'].to_f.clamp(0, 1_000_000),
      'payment_url' => payment_url(raw['payment_url']), 'instructions' => raw['instructions'].to_s.strip.first(500).presence,
      'hold_hours' => raw['hold_hours'].presence&.to_i&.clamp(1, 168) }.compact
  end

  def payment_url(raw)
    url = raw.to_s.strip
    url if url.match?(%r{\Ahttps?://\S+\z})
  end
end
