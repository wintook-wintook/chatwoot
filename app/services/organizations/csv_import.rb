# Plan-Organizaciones O4 — importar organizaciones de un CSV (Excel › Guardar como CSV UTF-8). Las columnas son las de
# Organizations::CsvFields (las mismas que da «Exportar»).
#
# Con la columna «id» se actualiza esa organización; si no, se busca por RFC o nombre y, si no existe, se crea (como
# prospecto, salvo «etapa» cliente; pasar a cliente queda en la bitácora). Lo vacío al actualizar deja lo que tenía.
#   catálogos (tipo_cliente, calificacion, giro, origen, zona, cobrador): por nombre; el que no existe se crea.
#   condicion_pago (nombre) y moneda (clave ISO): deben existir; si no, se reporta el renglón.
#   domicilio principal por partes; la ciudad se busca en su estado (y país) y, si no existe, se da de alta.
#   responsable: correo del usuario · contactos: correos o teléfonos separados por «;» que se ligan (no se inventan).
class Organizations::CsvImport
  COLUMNS = Organizations::CsvFields::COLUMNS
  F = Organizations::CsvFields

  # Por RFC o por nombre (sin distinguir mayúsculas); nil si no hay.
  def self.find(account, value)
    text = value.to_s.strip
    return if text.blank?

    account.organizations.find_by(tax_id: text.upcase) || account.organizations.where('LOWER(name) = ?', text.downcase).first
  end

  def initialize(account:, contacts:, user:)
    @account = account
    @contacts = contacts
    @user = user
  end

  def call(table)
    result = { created: 0, updated: 0, errors: [] }
    table.each.with_index(2) do |row, line|
      created = import_row(normalize(row))
      result[created ? :created : :updated] += 1
    rescue ArgumentError, ActiveRecord::RecordInvalid => e
      result[:errors] << { line: line, error: e.message }
    end
    result
  end

  private

  def normalize(row)
    row.to_h.transform_keys { |key| key.to_s.strip.downcase.tr(' ', '_') }.transform_values { |v| v.to_s.strip }
  end

  def import_row(row)
    organization = find_organization(row)
    created = organization.new_record?
    Organization.transaction do
      organization.assign_attributes(attributes(row))
      stage = stage_of(row)
      organization.stage = stage if created && stage
      organization.save!
      organization.change_stage!(stage, @user) if !created && stage
      Organizations::CsvAddress.new(@account, organization, row).save!
      link_contacts(organization, row['contactos'])
    end
    created
  end

  def find_organization(row)
    if row['id'].present?
      return @account.organizations.find_by(id: row['id']) ||
             raise(ArgumentError, I18n.t('organizations.import.not_found', id: row['id']))
    end

    self.class.find(@account, row['rfc']) || self.class.find(@account, row['nombre']) || @account.organizations.new
  end

  def stage_of(row)
    return if row['etapa'].blank?

    F::STAGES[row['etapa'].downcase] || raise(ArgumentError, invalid('etapa', row['etapa']))
  end

  def attributes(row)
    attrs = F::TEXT.to_h { |column, field| [field, row[column].presence] }
    attrs[:name] = row['nombre'].presence
    attrs[:kind] = kind(row['tipo'])
    F::BOOLEANS.each { |column, field| attrs[field] = F.boolean(row[column]) }
    F::LOOKUPS.each { |column, assoc| attrs[assoc] = lookup(assoc, row[column]) }
    attrs.merge(admin_attributes(row)).compact
  end

  def admin_attributes(row)
    { status: status(row['estatus']), suspended_on: date(row['fecha_suspension']), credit_limit: amount(row['limite_credito']),
      owner_id: find_owner(row['responsable'])&.id, payment_term: payment_term(row['condicion_pago']),
      currency: currency(row['moneda']) }
  end

  def kind(value)
    return if value.blank?

    F::KINDS[value.downcase] || raise(ArgumentError, invalid('tipo', value))
  end

  def status(value)
    return if value.blank?

    key = value.downcase.tr(' ', '_')
    F::STATUSES[key] || (Organization.statuses.key?(key) && key) || raise(ArgumentError, invalid('estatus', value))
  end

  def date(value)
    return if value.blank?

    Date.strptime(value, value.include?('/') ? '%d/%m/%Y' : '%Y-%m-%d')
  rescue Date::Error
    raise ArgumentError, invalid('fecha_suspension', value)
  end

  def amount(value)
    return if value.blank?

    clean = value.delete('$, ')
    clean.match?(/\A\d+(\.\d+)?\z/) ? clean.to_d : raise(ArgumentError, invalid('limite_credito', value))
  end

  # El catálogo por nombre; si no existe, se crea (como el giro desde el formulario).
  def lookup(kind, value)
    name = value.to_s.strip.first(100)
    return if name.blank?

    scope = CrmLookup.where(account_id: @account.id, kind: kind)
    scope.where('lower(name) = ?', name.downcase).first || scope.create!(name: name)
  end

  def payment_term(value)
    return if value.blank?

    @account.payment_terms.find_by('LOWER(name) = ?', value.downcase) || raise(ArgumentError, missing('condicion_pago', value))
  end

  def currency(value)
    return if value.blank?

    @account.crm_currencies.find_by('UPPER(iso_code) = ?', value.upcase) || raise(ArgumentError, missing('moneda', value))
  end

  def find_owner(email)
    return if email.blank?

    @account.users.find_by('LOWER(users.email) = ?', email.downcase) ||
      raise(ArgumentError, I18n.t('organizations.import.owner_not_found', value: email))
  end

  def invalid(column, value) = I18n.t('organizations.import.invalid', column: column, value: value)
  def missing(column, value) = I18n.t('organizations.import.missing', column: column, value: value)

  def find_contact(key)
    @contacts.find_by('LOWER(contacts.email) = ?', key.downcase) ||
      @contacts.find_by(phone_number: key.start_with?('+') ? key : "+#{key}") ||
      raise(ArgumentError, I18n.t('organizations.import.contact_not_found', value: key))
  end

  def link_contacts(organization, value)
    value.to_s.split(';').map(&:strip).compact_blank.each do |key|
      contact = find_contact(key)
      next if contact.organization_id == organization.id
      # Uno que ya está en otra no se cambia aquí: «Cambiar de organización» en el contacto.
      raise ArgumentError, I18n.t('organizations.import.contact_elsewhere', value: key) if contact.organization_id

      contact.update!(organization: organization)
    end
  end
end
