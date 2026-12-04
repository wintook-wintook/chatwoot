# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-PAGO-CLI — un pago que el cliente debe hacer (p. ej. «Pago de impuestos de
# noviembre»): concepto, monto, fecha límite y lo que le compartimos (línea de captura en la nota o un archivo).
# El cliente lo ve en su portal (/cliente/:token) y pulsa «Ya pagué» con su comprobante → reported; el despacho lo
# confirma (confirmed) o se lo regresa (pending, con el motivo en la nota). «Vencido» no se guarda: es pendiente con
# la fecha pasada.
class ClientPayment < ApplicationRecord
  STATUSES = %w[pending reported confirmed cancelled].freeze

  belongs_to :account
  belongs_to :organization, optional: true
  belongs_to :contact, optional: true
  belongs_to :user, optional: true
  belongs_to :confirmed_by, class_name: 'User', optional: true
  has_one_attached :attachment # lo que le compartimos (línea de captura, formato de pago)
  has_one_attached :proof # su comprobante

  validates :concept, presence: true, length: { maximum: 200 }
  validates :status, inclusion: { in: STATUSES }
  validates :due_on, presence: true
  validates :amount, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validate :one_client

  scope :open, -> { where(status: %w[pending reported]) }
  scope :ordered, -> { order(:due_on, :id) }

  # Los de una organización (y los de sus contactos) o los de un contacto.
  def self.for_client(account, organization_id: nil, contact_id: nil)
    scope = where(account_id: account.id)
    return scope.where(contact_id: contact_id) if organization_id.blank?

    people = account.contacts.where(organization_id: organization_id).select(:id)
    scope.where('client_payments.organization_id = :org OR client_payments.contact_id IN (:people)', org: organization_id, people: people)
  end

  def state(today = Date.current)
    status == 'pending' && due_on < today ? 'overdue' : status
  end

  def client = organization || contact

  def client_name = client&.name.to_s

  # A quién se le avisa: el responsable, si no el dueño de la organización, si no un administrador.
  def owner = user || organization&.owner || account.administrators.first

  # A quién se le escribe: el contacto, si no el primero de la organización.
  def recipient = contact || organization&.contacts&.order(:id)&.first

  def report!(file:, contact: nil, note: nil)
    raise ArgumentError, I18n.t('client_payments.errors.proof') if file.blank?
    raise ArgumentError, I18n.t('client_payments.errors.closed') unless status == 'pending'

    proof.attach(file)
    update!(status: 'reported', reported_at: Time.current, note: [note.to_s.strip.presence, self.note].compact.first)
    ClientPayments::Notices.new(self).reported!(contact)
  end

  def confirm!(user)
    update!(status: 'confirmed', confirmed_at: Time.current, confirmed_by: user)
  end

  # Se lo regresamos: vuelve a pendiente con el motivo y sin el comprobante.
  def return!(reason)
    proof.purge_later if proof.attached?
    update!(status: 'pending', reported_at: nil, note: reason.to_s.strip.presence || note)
  end

  private

  def one_client
    errors.add(:base, I18n.t('client_payments.errors.client')) if organization_id.blank? && contact_id.blank?
    %i[organization contact].each do |link|
      record = public_send(link)
      errors.add(link, 'no es de la cuenta') if record && record.account_id != account_id
    end
  end
end
