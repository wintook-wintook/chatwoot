# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-DOCS-MES — un documento que el cliente debe mandar (estados de cuenta, facturas,
# nómina…): cada mes (frequency monthly, día «day») o una sola vez (once). Cada periodo se vuelve una tarea del cliente
# en su portal (DocumentRequests::Generator); last_period es el último mes en que se le pidió.
class DocumentRequest < ApplicationRecord
  FREQUENCIES = %w[monthly once].freeze

  belongs_to :account
  belongs_to :organization, optional: true
  belongs_to :contact, optional: true
  belongs_to :user, optional: true

  validates :name, presence: true, length: { maximum: 200 }
  validates :frequency, inclusion: { in: FREQUENCIES }
  validates :day, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 31 }
  validate :one_client

  scope :active, -> { where(active: true) }

  def client_key = organization_id ? "org:#{organization_id}" : "contact:#{contact_id}"

  def client_name = (organization || contact)&.name.to_s

  # A quién se le pide en su portal: el contacto elegido o, de una organización, su primer contacto.
  def recipient
    contact || organization&.contacts&.order(:id)&.first
  end

  def due?(period)
    return false unless active
    return last_period.blank? if frequency == 'once'

    last_period != period
  end

  private

  def one_client
    errors.add(:base, 'elige una organización o un contacto') if organization_id.blank? && contact_id.blank?
  end
end
