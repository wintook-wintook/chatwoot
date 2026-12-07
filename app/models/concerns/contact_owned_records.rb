# frozen_string_literal: true

# Registros de la organización sin contacto (2026-12-07): al borrar un contacto, sus equipos y contratos que no son de
# ninguna organización se borran con él (antes ON DELETE cascade); los de una organización se quedan en ella y la FK
# (ON DELETE nullify) les quita el contacto. Antes de los demás `dependent` para que corra primero.
module ContactOwnedRecords
  extend ActiveSupport::Concern

  included do
    before_destroy :destroy_records_without_organization, prepend: true
  end

  private

  def destroy_records_without_organization
    contracts.where(organization_id: nil).find_each(&:destroy!)
    customer_assets.where(organization_id: nil).find_each(&:destroy!)
  end
end
