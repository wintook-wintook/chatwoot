# frozen_string_literal: true

# Registros de la organización sin contacto (2026-12-07): un equipo o contrato es del contacto, de la organización o de
# los dos (el contacto es «con quién se trata»). Nunca de ninguno (también lo cuida un CHECK en la base).
#   #client_name  la organización o, si no hay, el contacto (para títulos y listas)
#   #notify_contact  a quién avisarle: su contacto o, sin él, el contacto principal de la organización
#   #owned_by?(contact_id, organization_id)  ¿es de ese cliente? (un equipo de la organización sin contacto también)
module ContactOrOrganization
  extend ActiveSupport::Concern

  included do
    validate :contact_or_organization_present
  end

  def client_name = organization&.name || contact&.name

  def notify_contact = contact || organization&.main_contact

  def owned_by?(contact_id, organization_id)
    (contact_id.present? && self.contact_id == contact_id) || (organization_id.present? && self.organization_id == organization_id)
  end

  private

  def contact_or_organization_present
    errors.add(:base, I18n.t('client_records.errors.contact_or_organization')) if contact_id.blank? && organization_id.blank?
  end
end
