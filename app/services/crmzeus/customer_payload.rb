# CrmZeus E1 — organización de Wintook → body de `upd_Organizacion` de CRMZeus (siempre como cliente, TIPO_ORG 1).
# Sin crmzeus_id es alta; con él se mandan CLIENTE_ID, CLAVE_CLIENTE_ID y DIR_CLI_ID para que CRMZeus actualice. Los vacíos
# no se mandan (en v2 lo que no se manda no se toca). Wintook no valida datos: eso lo hace CRMZeus.
#
#   payload = Crmzeus::CustomerPayload.new(organization, matcher)
#   payload.body   # => { 'TIPO_ORG' => 1, 'RAZON_SOCIAL' => …, … }
class Crmzeus::CustomerPayload
  # Catálogo del matcher → asociación de la organización (el vendedor es el responsable).
  CATALOG_ASSOCIATIONS = { seller: :owner }.freeze

  def initialize(organization, matcher)
    @organization = organization
    @matcher = matcher
  end

  def body
    @body ||= link.merge(general).merge(taxes_and_credit).merge(catalogs).merge(address).compact
  end

  private

  attr_reader :organization, :matcher

  def link
    {
      'TIPO_ORG' => 1,
      'CLIENTE_ID' => organization.crmzeus_id,
      'CLAVE_CLIENTE_ID' => organization.crmzeus_key_id,
      'DIR_CLI_ID' => organization.crmzeus_address_id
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
    Crmzeus::CatalogMatcher::CATALOGS.to_h do |kind, (_endpoint, id_field)|
      name = organization.public_send(CATALOG_ASSOCIATIONS.fetch(kind, kind))&.name
      [id_field, matcher.id_for(kind, name, fallback: organization.crmzeus_id.blank?)] # la predeterminada solo en el alta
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

  def primary_address
    @primary_address ||= organization.addresses.find(&:is_primary?) || organization.addresses.first
  end
end
