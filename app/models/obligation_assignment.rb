# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — una obligación que se le atiende a un cliente (organización o contacto),
# con su responsable. Cada mes en que vence se vuelve un ClientObligation (Obligations::Calendar).
class ObligationAssignment < ApplicationRecord
  belongs_to :account
  belongs_to :obligation_type
  belongs_to :organization, optional: true
  belongs_to :contact, optional: true
  belongs_to :user, optional: true
  has_many :client_obligations, dependent: :destroy

  validate :one_client
  validate :same_account

  scope :active, -> { where(active: true) }

  def client = organization || contact

  def client_key = organization_id ? "org:#{organization_id}" : "contact:#{contact_id}"

  def client_name = client&.name.to_s

  # Quién la atiende: el responsable, si no el dueño de la organización.
  def owner = user || organization&.try(:owner)

  private

  def one_client
    errors.add(:base, 'elige una organización o un contacto') if organization_id.blank? == contact_id.blank?
  end

  def same_account
    [obligation_type, organization, contact].compact.each do |record|
      errors.add(:base, 'no es de la cuenta') if record.account_id != account_id
    end
    errors.add(:user, 'no es de la cuenta') if user && !account.users.exists?(user.id)
  end
end
