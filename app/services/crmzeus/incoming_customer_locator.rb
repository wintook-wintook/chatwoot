# CrmZeus E5 — ¿a qué organización de Wintook le toca el aviso de CRMZeus? (decisión del usuario 2026-12-18)
#   1. La ligada a ese CLIENTE_ID                                      → :updated
#   2. Si no hay: una sin ligar con el mismo RFC (sin los genéricos) o el mismo nombre (comercial o razón social)
#      → :linked (se le pone el CLIENTE_ID; si ya está ligada a otro, Conflict)
#   3. Si tampoco: una nueva, empresa y cliente                         → :created
# El Distribuidor no liga ni da de alta: solo actualiza las que ve (nil).
# Prospectos (2026-12-19): TIPO_ORG 2 da de alta como prospecto. Un prospecto de CRMZeus no se liga a un cliente de Wintook
# (Conflict: allá habría que convertirlo primero); la etapa de la ligada la ajusta Crmzeus::IncomingCustomer.
#
#   organization, mode = Crmzeus::IncomingCustomerLocator.new(account, body, scope: scope, create: true).call
class Crmzeus::IncomingCustomerLocator
  class Conflict < StandardError; end

  GENERIC_TAX_IDS = %w[XAXX010101000 XEXX010101000].freeze

  def initialize(account, body, scope:, create:)
    @account = account
    @body = body.to_h.stringify_keys
    @scope = scope
    @create = create
  end

  def call
    linked = @scope.find_by(crmzeus_id: crmzeus_id)
    return [linked, :updated] if linked
    return [nil, nil] unless @create

    existing = by_tax_id || by_name
    return [link(existing), :linked] if existing

    [build, :created]
  end

  private

  def crmzeus_id = @body['CLIENTE_ID'].to_i

  def by_tax_id
    tax_id = @body['RFC_CURP'].to_s.strip.upcase
    return if tax_id.blank? || GENERIC_TAX_IDS.include?(tax_id)

    @account.organizations.find_by('upper(tax_id) = ?', tax_id)
  end

  def by_name
    names = [@body['NOMBRE_COMERCIAL'], @body['RAZON_SOCIAL']].map { |name| name.to_s.strip.downcase }.compact_blank.uniq
    return if names.empty?

    @account.organizations.company.where('lower(name) IN (?)', names).first
  end

  def link(organization)
    if organization.crmzeus_id.present?
      raise Conflict, I18n.t('organizations.crmzeus_incoming.linked_to_other', name: organization.name, id: organization.crmzeus_id)
    end
    raise Conflict, I18n.t('organizations.crmzeus_incoming.customer_in_wintook', name: organization.name) if prospect? && organization.customer?

    organization.crmzeus_id = crmzeus_id
    organization
  end

  def build
    @account.organizations.new(crmzeus_id: crmzeus_id, kind: :company, stage: prospect? ? :prospect : :customer)
  end

  def prospect? = Crmzeus::IncomingCustomer.prospect?(@body)
end
