# frozen_string_literal: true

# CrmZeus S1 — lector según el tipo de ERP de la conexión (orden: Contpaq → MyBusiness → Microsip → SAE).
module Crm::Sync::Readers
  NOT_READY = 'La sincronización con %<erp>s todavía no está disponible.'
  ERP_NAMES = { 'contpaq' => 'CONTPAQi', 'mybusiness' => 'MyBusiness POS', 'microsip' => 'Microsip', 'sae' => 'Aspel SAE' }.freeze

  module_function

  def for(connection)
    case connection.erp_type
    when 'contpaq' then Crm::Sync::Readers::Contpaq.new(connection)
    else raise Crm::Sync::Error, format(NOT_READY, erp: ERP_NAMES.fetch(connection.erp_type, connection.erp_type))
    end
  end
end
