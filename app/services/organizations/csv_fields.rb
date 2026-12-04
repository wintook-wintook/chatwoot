# Organizaciones › Exportar / Importar CSV (2026-12-03): las mismas columnas en los dos sentidos, en el orden del
# formulario, para exportar, corregir en Excel y volver a importar. Los campos de CRM Zeus van con su nombre en
# español; los catálogos por nombre; el domicilio principal por partes.
module Organizations::CsvFields
  COLUMNS = %w[id nombre clave tipo etapa estatus fecha_suspension motivo_suspension razon_social rfc
               tipo_cliente calificacion giro origen zona telefono correo correo_facturas sitio_web dominio_correo
               calle num_exterior num_interior colonia poblacion codigo_postal ciudad estado pais
               responsable respetar_vendedor cobrador condicion_pago moneda limite_credito uso_cfdi forma_pago_sat
               cobra_impuestos retiene_impuestos notas contactos].freeze

  KINDS = { 'empresa' => :company, 'company' => :company, 'publico_en_general' => :general_public,
            'público en general' => :general_public, 'publico en general' => :general_public,
            'general_public' => :general_public }.freeze
  STAGES = { 'prospecto' => :prospect, 'prospect' => :prospect, 'cliente' => :customer, 'customer' => :customer }.freeze
  STATUSES = { 'activo' => 'active', 'credito_suspendido' => 'credit_suspended', 'ventas_suspendidas' => 'sales_suspended',
               'moroso' => 'delinquent', 'baja' => 'inactive' }.freeze
  # Columna → campo de texto de la organización (tal cual).
  TEXT = { 'clave' => :key, 'motivo_suspension' => :suspension_reason, 'razon_social' => :legal_name, 'rfc' => :tax_id,
           'telefono' => :phone_number, 'correo' => :email, 'correo_facturas' => :invoice_email, 'sitio_web' => :website,
           'dominio_correo' => :email_domain, 'uso_cfdi' => :cfdi_use, 'forma_pago_sat' => :sat_payment_form,
           'notas' => :notes }.freeze
  # Columna → catálogo de la organización (CrmLookup); por nombre, se crea si no existe.
  LOOKUPS = { 'tipo_cliente' => :customer_type, 'calificacion' => :rating, 'giro' => :industry, 'origen' => :origin,
              'zona' => :zone, 'cobrador' => :collector }.freeze
  BOOLEANS = { 'respetar_vendedor' => :respect_seller, 'cobra_impuestos' => :charge_taxes,
               'retiene_impuestos' => :withholds_taxes }.freeze
  # Columna → campo del domicilio principal (CrmOrganizationAddress).
  ADDRESS = { 'calle' => :street, 'num_exterior' => :exterior_number, 'num_interior' => :interior_number,
              'colonia' => :neighborhood, 'poblacion' => :town, 'codigo_postal' => :postal_code }.freeze
  EXPORT_INCLUDES = [:owner, :payment_term, :currency, :contacts, *LOOKUPS.values,
                     { addresses: { city: { state: :country } } }].freeze

  module_function

  def yes?(value) = %w[si sí s yes y true 1 x].include?(value.to_s.strip.downcase)
  def boolean(value) = value.blank? ? nil : yes?(value)
  def si_no(value) = value ? 'si' : 'no'

  # Un renglón del CSV con los datos de la organización.
  def row(org)
    address = org.addresses.find(&:is_primary)
    values = general_values(org).merge(admin_values(org), address_values(address))
    TEXT.each { |column, field| values[column] = org[field] }
    LOOKUPS.each { |column, assoc| values[column] = org.public_send(assoc)&.name }
    BOOLEANS.each { |column, field| values[column] = si_no(org[field]) }
    COLUMNS.map { |column| values[column] }
  end

  def general_values(org)
    { 'id' => org.id, 'nombre' => org.name, 'tipo' => KINDS.key(org.kind.to_sym), 'etapa' => STAGES.key(org.stage.to_sym),
      'estatus' => STATUSES.key(org.status), 'fecha_suspension' => org.suspended_on&.iso8601,
      'contactos' => org.contacts.filter_map { |c| c.email.presence || c.phone_number }.join(';') }
  end

  def admin_values(org)
    { 'limite_credito' => org.credit_limit.to_f.positive? ? org.credit_limit.to_s('F') : nil,
      'responsable' => org.owner&.email, 'condicion_pago' => org.payment_term&.name, 'moneda' => org.currency&.iso_code }
  end

  def address_values(address)
    state = address&.city&.state
    values = { 'ciudad' => address&.city&.name, 'estado' => state&.name, 'pais' => state&.country&.name }
    ADDRESS.each { |column, field| values[column] = address&.[](field) }
    values
  end
end
