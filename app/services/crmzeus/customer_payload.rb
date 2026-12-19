# CrmZeus E1 — organización de Wintook → body de `upd_Organizacion` de CRMZeus. Sin crmzeus_id es alta; con él se mandan
# CLIENTE_ID, CLAVE_CLIENTE_ID y DIR_CLI_ID para que CRMZeus actualice. Wintook no valida datos: eso lo hace CRMZeus.
# Prospectos (2026-12-19): el cliente va con TIPO_ORG 1 y el prospecto con TIPO_ORG 2 (tabla PROSPECTOS de CRMZeus, sin
# clave ni domicilio aparte). Convertir un prospecto ligado = TIPO_ORG 2 + CONVERT true + su CLIENTE_ID, como la pantalla
# de CRMZeus: allá pasa a CLIENTES con el mismo id.
# Vacíos (v2: lo que no se manda no se toca; lo que va en null se borra):
#   - alta: no se mandan.
#   - actualización: van en null para borrarlos en CRMZeus (decisión del usuario 2026-12-17), salvo KEEP_WHEN_BLANK (los que
#     la pantalla de CRMZeus exige; la API no los valida) y los ids de la liga (con null CRMZeus crearía otra clave u otro
#     domicilio). La CLAVE vacía tampoco: CRMZeus le asignaría otro consecutivo. Un catálogo con valor en Wintook que no
#     existe en CRMZeus no se manda (conserva el suyo); sin domicilio principal no se manda ningún dato de domicilio.
#
#   payload = Crmzeus::CustomerPayload.new(organization, matcher)                    # según su etapa
#   payload = Crmzeus::CustomerPayload.new(organization, matcher, target: :customer) # «Convertir a cliente»
#   payload = Crmzeus::CustomerPayload.new(organization, matcher, linked_as: :prospect) # recién ligado a un prospecto (409)
#   payload.body   # => { 'TIPO_ORG' => 1, 'RAZON_SOCIAL' => …, … }
class Crmzeus::CustomerPayload
  # Catálogo del matcher → asociación de la organización (el vendedor es el responsable).
  CATALOG_ASSOCIATIONS = { seller: :owner }.freeze
  # Obligatorios en la pantalla de CRMZeus (crm/orgs/form.js): vacíos en Wintook no se mandan ni en la actualización.
  KEEP_WHEN_BLANK = %w[CLIENTE_ID CLAVE_CLIENTE_ID DIR_CLI_ID CLAVE RAZON_SOCIAL NOMBRE_COMERCIAL TIPO_CLIENTE_ID MONEDA_ID
                       COND_PAGO_ID NOMBRE_CALLE CIUDAD_ID ESTADO_ID PAIS_ID].freeze
  TIPO_ORG = { customer: 1, prospect: 2 }.freeze

  # target: lo que debe quedar en CRMZeus (:customer o :prospect); por omisión, la etapa de la organización.
  # linked_as: lo que es hoy en CRMZeus el registro ligado; por omisión, la etapa (en Wintook el prospecto ligado es
  # prospecto allá y el cliente ligado, cliente). Distinto solo al ligar uno que ya existía (Crmzeus::CustomerSync).
  def initialize(organization, matcher, target: nil, linked_as: nil)
    @organization = organization
    @matcher = matcher
    @target = (target || organization.stage).to_sym
    @linked_as = (linked_as || organization.stage).to_sym
  end

  def body
    @body ||= link.merge(general).merge(taxes_and_credit).merge(catalogs).merge(address)
                  .transform_values { |value| value.is_a?(String) ? value.presence : value }
                  .reject { |field, value| value.nil? && !clear?(field) }
  end

  # El de CRMZeus: el principal o, si no hay, el primero (Crmzeus::CustomerSync lo revisa antes del alta).
  def primary_address
    @primary_address ||= organization.addresses.find(&:is_primary?) || organization.addresses.first
  end

  # Un prospecto ligado en CRMZeus que pasa a cliente.
  def convert?
    @target == :customer && @linked_as == :prospect && update?
  end

  # Queda como cliente en CRMZeus sin serlo antes: alta de cliente o conversión (las que exigen calle y ciudad).
  def becomes_customer?
    @target == :customer && (!update? || convert?)
  end

  private

  attr_reader :organization, :matcher

  def update?
    organization.crmzeus_id.present?
  end

  def prospect?
    @target == :prospect || convert?
  end

  # En la actualización un vacío va en null (se borra en CRMZeus), salvo los obligatorios y los catálogos sin coincidencia.
  # El vendedor es obligatorio en CRMZeus si se respeta el vendedor.
  def clear?(field)
    return false if !update? || KEEP_WHEN_BLANK.include?(field) || @unmatched.include?(field) || field == 'CONVERT'

    !(field == 'VENDEDOR_ID' && organization.respect_seller)
  end

  # El prospecto no tiene clave ni domicilio aparte (CLAVE_CLIENTE_ID / DIR_CLI_ID): al convertir CRMZeus los crea.
  def link
    {
      'TIPO_ORG' => TIPO_ORG.fetch(prospect? ? :prospect : :customer),
      'CONVERT' => (true if convert?),
      'CLIENTE_ID' => organization.crmzeus_id,
      'CLAVE_CLIENTE_ID' => (organization.crmzeus_key_id unless prospect?),
      'DIR_CLI_ID' => (organization.crmzeus_address_id unless prospect?)
    }
  end

  def general
    {
      'RAZON_SOCIAL' => organization.legal_name.presence || organization.name,
      'NOMBRE_COMERCIAL' => organization.name,
      'CLAVE' => organization.key.presence,
      'RFC_CURP' => address_or(:tax_id, organization.tax_id),
      'TELEFONO1' => address_or(:phone, organization.phone_number),
      'TELEFONO2' => address_or(:phone2, nil),
      'EMAIL' => address_or(:email, organization.email)
    }
  end

  def taxes_and_credit
    {
      'CORREO_ENVIO' => organization.invoice_email,
      'USO_CFDI' => organization.cfdi_use,
      'FORMA_PAGO_SAT' => organization.sat_payment_form,
      'LIMITE_CREDITO' => organization.credit_limit.to_f,
      'ESTATUS' => organization.status_before_type_cast,
      'FECHA_SUSP' => organization.suspended_on&.iso8601,
      'CAUSA_SUSP' => organization.suspension_reason,
      'COBRAR_IMPTOS' => organization.charge_taxes,
      'RETIENE_IMPTOS' => organization.withholds_taxes,
      'RESPETAR_VENDEDOR' => organization.respect_seller
    }
  end

  def catalogs
    @unmatched = []
    Crmzeus::CatalogMatcher::CATALOGS.to_h do |kind, (_endpoint, id_field)|
      name = organization.public_send(CATALOG_ASSOCIATIONS.fetch(kind, kind))&.name
      id = matcher.id_for(kind, name, fallback: !update? || convert?) # la predeterminada en el alta y al convertir
      @unmatched << id_field if id.nil? && name.present?
      [id_field, id]
    end
  end

  def address
    return {} unless primary_address

    {
      'NOMBRE_CALLE' => primary_address.street,
      'NUM_EXTERIOR' => primary_address.exterior_number,
      'NUM_INTERIOR' => primary_address.interior_number,
      'COLONIA' => primary_address.neighborhood,
      'POBLACION' => primary_address.town,
      'REFERENCIA' => primary_address.reference,
      'CODIGO_POSTAL' => primary_address.postal_code
    }.merge(matcher.location_ids(primary_address.city))
  end

  # El dato del domicilio principal y, si no lo tiene, el de la organización.
  def address_or(attribute, fallback)
    primary_address&.public_send(attribute).presence || fallback
  end
end
