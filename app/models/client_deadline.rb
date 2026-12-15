# frozen_string_literal: true

# == Schema Information
#
# Table name: client_deadlines
#
#  id              :bigint           not null, primary key
#  expires_on      :date             not null
#  kind            :string           default("efirma"), not null
#  label           :string
#  notified_days   :integer
#  rfc             :string
#  serial          :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  organization_id :bigint           not null
#  user_id         :bigint
#
# Indexes
#
#  index_client_deadlines_on_account_id_and_expires_on  (account_id,expires_on)
#  index_client_deadlines_on_organization_id            (organization_id)
#
# Vencimientos del cliente (va con Obligaciones, capacidad :client_deadlines): lo que se le vence a cada cliente y lo
# deja sin poder facturar o presentar (e.firma y CSD del SAT, o lo que sea: poder notarial, licencia, opinión de
# cumplimiento). Con el .cer (la parte pública del certificado) se leen solos la fecha, el RFC y el número
# (ClientDeadlines::Certificate). Nunca se guarda el .key ni la contraseña. Avisos: ClientDeadlines::Notices.
class ClientDeadline < ApplicationRecord
  KINDS = %w[efirma csd other].freeze
  SOON_DAYS = 60

  belongs_to :account
  belongs_to :organization
  belongs_to :user, optional: true
  has_one_attached :certificate
  include UploadRulesCheck # reglas de archivos (2026-12-11)
  upload_rules :certificate, context: :field

  validates :kind, inclusion: { in: KINDS }
  validates :expires_on, presence: true
  validates :label, presence: true, length: { maximum: 80 }, if: -> { kind == 'other' }
  validate :same_account

  before_save :restart_notices, if: :expires_on_changed?

  scope :ordered, -> { order(:expires_on, :id) }

  def name = kind == 'other' ? label.to_s : I18n.t("client_deadlines.kinds.#{kind}")

  def days_left(today = Date.current) = (expires_on - today).to_i

  # expired (ya venció) · soon (dentro de 60 días) · ok
  def state(today = Date.current)
    left = days_left(today)
    return 'expired' if left.negative?

    left <= SOON_DAYS ? 'soon' : 'ok'
  end

  # A quién se le avisa: el responsable, si no el dueño de la organización, si no un administrador.
  def owner = user || organization&.owner || account.administrators.first

  # A quién se le escribe: el primer contacto de la organización.
  def recipient = organization&.contacts&.order(:id)&.first

  private

  # Renovado (otra fecha): los avisos vuelven a empezar.
  def restart_notices
    self.notified_days = nil
  end

  def same_account
    %i[organization user].each do |link|
      record = public_send(link)
      next unless record

      owner_account = link == :user ? record.accounts.exists?(id: account_id) : record.account_id == account_id
      errors.add(link, 'no es de la cuenta') unless owner_account
    end
  end
end
