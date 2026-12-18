# frozen_string_literal: true

# CrmZeus S3 — escribe en organizations un cliente leído del ERP (master2 `contpaq.js` validate + save 'clientes'). El
# ERP pisa a Wintook. Cómo se encuentra la organización (decisión del usuario 2026-12-18):
#   1. por la liga (`erp_id`);
#   2. si no, por la clave (`key`); si esa ya está ligada a otro cliente del ERP, error;
#   3. si no, una sin liga con el mismo RFC (sin los genéricos XAXX/XEXX);
#   4. si no, una empresa sin liga que se llame igual;
#   5. si no hay, se crea como empresa y cliente.
# La que era prospecto pasa a cliente (queda en su bitácora). Reglas:
#   - Nombre repetido (Wintook no lo permite) → «NOMBRE (CLAVE)» con aviso.
#   - RFC genérico o vacío → sin RFC; si otra organización ya tiene ese RFC, se conserva el suyo y avisa.
#   - Vendedor → el usuario ligado en Vendedores (account_users.erp_seller_id); sin liga se conserva el responsable y avisa.
#   - Días de crédito → condición de pago (Crm::Sync::CreditTerm). Moneda, tipo de cliente y calificación por su liga: si
#     no se han sincronizado, error (como S2). Uso de CFDI y forma de pago SAT también (master2 no los lee).
#   - Si la sincronización lo había dado de baja (CustomerRetirement) y el ERP lo reactivó, vuelve a Activo.
# Domicilios: Crm::Sync::CustomerAddresses. Todo o nada por cliente.
class Crm::Sync::CustomerWriter
  GENERIC_TAX_IDS = %w[XAXX010101000 XEXX010101000].freeze

  def initialize(account, user = nil)
    @account = account
    @user = user
  end

  # Devuelve los avisos ([] si no hay); si no se puede guardar, Crm::Sync::Error con el motivo.
  def write(row)
    @row = row.to_h.deep_stringify_keys
    @notes = []
    check_row!
    ActiveRecord::Base.transaction(requires_new: true) { save_customer! }
    @notes
  rescue ActiveRecord::RecordInvalid => e
    raise Crm::Sync::Error, e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    raise Crm::Sync::Error, 'Ya existe otra organización con el mismo nombre, clave o RFC.'
  end

  private

  attr_reader :row

  def check_row!
    raise Crm::Sync::Error, 'Falta el id del ERP.' if row['erp_id'].blank?
    raise Crm::Sync::Error, 'El nombre no ha sido definido.' if clean_name.blank?
    raise Crm::Sync::Error, 'La clave no ha sido definida.' if code.blank?
  end

  def save_customer!
    organization = find_organization
    was_prospect = organization.persisted? && organization.prospect?
    organization.assign_attributes(basics(organization))
    organization.assign_attributes(commercial)
    assign_unique_fields(organization)
    assign_owner(organization)
    reactivate(organization)
    organization.save!
    Crm::Sync::CustomerAddresses.new(organization, @notes).save!(row['addresses'])
    organization.change_stage!(:customer, @user) if was_prospect
  end

  def find_organization
    organizations = @account.organizations
    organizations.find_by(erp_id: row['erp_id'].to_s) || by_code(organizations) || by_tax_id(organizations) ||
      organizations.company.where(erp_id: nil).find_by('LOWER(name) = ?', clean_name.downcase) ||
      organizations.new(kind: :company, stage: :customer, created_by: @user)
  end

  def by_code(organizations)
    found = organizations.find_by('LOWER(key) = ?', code.downcase)
    return unless found
    raise Crm::Sync::Error, "La clave #{code} ya está ligada a otro cliente del ERP (id #{found.erp_id})." if found.erp_id

    found
  end

  def by_tax_id(organizations)
    tax_id && organizations.where(erp_id: nil).find_by('UPPER(tax_id) = ?', tax_id)
  end

  def basics(organization)
    { erp_id: row['erp_id'].to_s, erp_synced_at: Time.current, updated_by: @user, name: name_for(organization),
      legal_name: (row['legal_name'].presence || clean_name).to_s.squish.first(100) }
  end

  # Tipo de cliente y calificación vacíos en el ERP quitan los de Wintook; la moneda vacía no (se conserva).
  def commercial
    values = { credit_limit: row['credit_limit'].to_s.to_d, invoice_email: text('invoice_email'), cfdi_use: text('cfdi_use', 4),
               sat_payment_form: text('sat_payment_form', 3), payment_term: payment_term,
               customer_type: lookup(:customer_type, 'customer_type', 'El tipo de cliente'),
               rating: lookup(:rating, 'rating', 'La calificación') }
    found = currency
    found ? values.merge(currency: found) : values
  end

  def code = row['code'].to_s.squish.first(20)
  def clean_name = row['name'].to_s.squish.first(200)

  def text(field, max = nil)
    value = row[field].to_s.squish.presence
    max && value ? value.first(max) : value
  end

  def tax_id
    value = row['tax_id'].to_s.strip.upcase.presence
    value unless value.nil? || GENERIC_TAX_IDS.include?(value)
  end

  # El ERP deja repetir nombres y Wintook no (entre empresas): el segundo lleva su clave.
  def name_for(organization)
    others = @account.organizations.company.where.not(id: organization.id)
    return clean_name unless organization.company? && others.exists?(['LOWER(name) = ?', clean_name.downcase])

    name = "#{clean_name.first(185)} (#{code})"
    @notes << "el nombre ya existe en Wintook; quedó como «#{name}»"
    name
  end

  # Clave y RFC son únicos en la cuenta: si los tiene otra organización, se conservan los suyos y se avisa.
  def assign_unique_fields(organization)
    others = @account.organizations.where.not(id: organization.id)
    if others.exists?(['LOWER(key) = ?', code.downcase])
      @notes << "la clave #{code} ya la tiene otra organización; se conservó la suya"
    else
      organization.key = code
    end
    return organization.tax_id = nil unless tax_id
    return organization.tax_id = tax_id unless others.exists?(['UPPER(tax_id) = ?', tax_id])

    @notes << "el RFC #{tax_id} ya lo tiene otra organización; no se cambió"
  end

  def assign_owner(organization)
    return if row['seller_erp_id'].blank?

    user = @account.account_users.find_by(erp_seller_id: row['seller_erp_id'].to_s)&.user
    return organization.owner = user if user

    @notes << "el vendedor «#{row['seller'] || row['seller_erp_id']}» no está ligado a un usuario (pestaña Vendedores)"
  end

  def reactivate(organization)
    return unless organization.status_inactive? && organization.suspension_reason == Crm::Sync::CustomerRetirement::REASON

    organization.assign_attributes(status: :active, suspended_on: nil, suspension_reason: nil)
    @notes << 'reactivado: volvió a estar activo en el ERP'
  end

  def payment_term
    term, created = Crm::Sync::CreditTerm.for(@account, row['credit_days'])
    @notes << "se agregó la condición de pago «#{term.name}»" if created
    term
  end

  # Sin moneda en el ERP se conserva la de Wintook.
  def currency
    erp_id = row['currency_erp_id'].presence
    return unless erp_id

    @account.crm_currencies.find_by(erp_id: erp_id.to_s) ||
      raise(Crm::Sync::Error, "La moneda «#{row['currency'] || erp_id}» no ha sido sincronizada.")
  end

  def lookup(kind, field, label)
    erp_id = row["#{field}_erp_id"].presence
    return unless erp_id

    @account.crm_lookups.where(kind: kind).find_by(erp_id: erp_id.to_s) ||
      raise(Crm::Sync::Error, "#{label} «#{row[field] || erp_id}» no ha sido sincronizado.")
  end
end
