# frozen_string_literal: true

# Expediente del cliente — sus categorías son un catálogo de la cuenta (CrmLookup kind file_category, en Catálogos).
# La primera vez se crean las de base; el Administrador (o Dali · Constructor) las cambia según el giro.
module ClientFiles::Categories
  DEFAULTS = %w[Contrato Factura Identificación Evidencia Plano Otro].freeze

  module_function

  def for(account)
    scope = account.crm_lookups.file_category
    seed(account) unless scope.exists?
    scope.active.ordered
  end

  def seed(account, names = DEFAULTS)
    names.each_with_index do |name, index|
      account.crm_lookups.file_category.find_or_create_by!(name: name) { |lookup| lookup.position = index + 1 }
    end
  end

  def json(lookup) = { id: lookup.id, name: lookup.name }
end
