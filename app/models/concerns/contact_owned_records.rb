# frozen_string_literal: true

# Al borrar un contacto, lo suyo pasa a su empresa (2026-12-07): casos, tareas, tareas agendadas, equipos y contratos se
# quedan en la organización sin contacto; cotizaciones y mantenimientos (que necesitan a quién mandarse) pasan al contacto
# principal de la organización (o al que platicó más reciente). La organización es la del registro o, si no tiene, la del
# contacto. Si es el único contacto de una organización con cotizaciones o mantenimientos, no se borra: hay que dar de
# alta otro antes. Lo que no es de ninguna organización se borra con él, como siempre (los casos se quedan sin contacto).
# Antes de los demás `dependent` (prepend) para que corra primero.
module ContactOwnedRecords
  extend ActiveSupport::Concern

  # Se quedan en la organización sin contacto.
  WITHOUT_CONTACT = %i[case_tickets case_tasks case_meetings customer_assets contracts].freeze
  # Pasan a otro contacto de la organización.
  TO_HEIR = %i[quotes maintenance_plans].freeze

  included do
    before_destroy :hand_over_to_organization, prepend: true
  end

  private

  def hand_over_to_organization
    return throw(:abort) unless heirs_available?

    WITHOUT_CONTACT.each { |kind| hand_over(kind) { { contact_id: nil } } }
    TO_HEIR.each { |kind| hand_over(kind) { |org_id| { contact_id: heir(org_id).id } } }
    contracts.where(organization_id: nil).find_each(&:destroy!)
    customer_assets.where(organization_id: nil).find_each(&:destroy!)
  end

  # Lo suyo que es de una organización (la del registro o la del contacto) pasa a ella.
  def hand_over(kind)
    scope = account.public_send(kind).where(contact_id: id)
    scope.where(organization_id: nil).update_all(organization_id: organization_id) if organization_id # rubocop:disable Rails/SkipsModelValidations
    scope.where.not(organization_id: nil).distinct.pluck(:organization_id).each do |org_id|
      scope.where(organization_id: org_id).update_all(yield(org_id).merge(updated_at: Time.current)) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def heirs_available?
    orgs = TO_HEIR.flat_map { |kind| owned_organization_ids(kind) }.uniq
    missing = orgs.reject { |org_id| heir(org_id) }
    return true if missing.empty?

    names = Organization.where(id: missing).pluck(:name).join(', ')
    errors.add(:base, I18n.t('client_records.errors.last_contact', organization: names))
    false
  end

  def owned_organization_ids(kind)
    account.public_send(kind).where(contact_id: id).distinct.pluck(:organization_id).filter_map { |org_id| org_id || organization_id }
  end

  # Quien se queda con lo suyo: el principal de la organización o el que platicó más reciente (nunca él mismo).
  def heir(org_id)
    @heirs ||= {}
    return @heirs[org_id] if @heirs.key?(org_id)

    organization = Organization.find_by(id: org_id)
    others = organization ? organization.contacts.where.not(id: id) : Contact.none
    primary = organization && others.find_by(id: organization.primary_contact_id)
    @heirs[org_id] = primary || others.order(Arel.sql('last_activity_at DESC NULLS LAST'), :id).first
  end
end
