# frozen_string_literal: true

# Un contacto en varias organizaciones (2026-12-09): las OTRAS organizaciones con las que trabaja un contacto, además de
# su principal (contacts.organization_id), con su papel en cada una («contador», «compras», «dueño»…). La principal no
# va aquí. En los casos, cotizaciones, contratos y equipos se elige de cuál de sus organizaciones es el registro.
class ContactOrganization < ApplicationRecord
  MAX_ROLE = 60

  belongs_to :account
  belongs_to :contact
  belongs_to :organization

  before_validation :clean_role
  validates :organization_id, uniqueness: { scope: :contact_id }
  validate :same_account
  validate :not_the_principal

  private

  def clean_role
    self.role = role.to_s.squish.first(MAX_ROLE).presence
  end

  def same_account
    return if contact.nil? || organization.nil?
    return if contact.account_id == account_id && organization.account_id == account_id

    errors.add(:organization_id, 'no es de la cuenta')
  end

  def not_the_principal
    errors.add(:organization_id, :principal) if contact && organization_id == contact.organization_id
  end
end
