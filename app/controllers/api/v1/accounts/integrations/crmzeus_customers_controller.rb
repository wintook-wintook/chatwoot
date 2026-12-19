# CrmZeus E5 — CRMZeus avisa a Wintook que cambió un cliente o un prospecto (2026-12-19; organización o dirección
# principal). Lo llama CRMZeus con el token de Wintook que cada usuario guarda en su Configuración › Wintook, así que el
# cambio queda a su nombre.
#
#   POST /integrations/crmzeus/customers   body de v2/org/upd_Organizacion + nombre de cada catálogo (CLIENTE_ID obligatorio;
#                                          TIPO_ORG 1 cliente | 2 prospecto, sin TIPO_ORG = cliente)
#     → 200 { error: false, mode, organization_id, notes: [...] }
#           mode: updated (ya estaba ligada) | linked (una sin ligar con su RFC o nombre) | created (alta nueva, 2026-12-18)
#           notes: lo que no se pudo tomar, p. ej. un catálogo que Wintook no tiene
#     → 404 { error: true, message }         solo el Distribuidor: ese CLIENTE_ID no está en las que ve (no liga ni da de alta)
#     → 403 { error: true, message }         el usuario no puede editar Clientes
#     → 422 { error: true, message }         sin integración, TIPO_ORG o un dato no es válido, la que coincide está ligada a
#                                            otro cliente o es cliente en Wintook y llega como prospecto
#
# Permisos (decisión del usuario 2026-12-18): basta con poder editar Clientes; «solo lo suyo» no se aplica porque CRMZeus ya
# autorizó el cambio. El Distribuidor sí queda limitado a las organizaciones que ve.
class Api::V1::Accounts::Integrations::CrmzeusCustomersController < Api::V1::Accounts::BaseController
  def create
    rejection = check_request
    return fail_with(*rejection) if rejection

    organization, mode = locate
    return fail_with(:not_found, 'not_linked', id: params[:CLIENTE_ID]) unless organization

    notes = Crmzeus::IncomingCustomer.new(organization, customer_params, Current.user, mode: mode).apply!
    render json: { error: false, mode: mode, organization_id: organization.id, notes: notes }
  rescue Crmzeus::IncomingCustomerLocator::Conflict => e
    render json: { error: true, message: e.message }, status: :unprocessable_entity
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: true, message: e.record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  private

  # [status, clave del mensaje, args] si no se puede aplicar.
  def check_request
    return [:forbidden, 'forbidden'] unless access_grant.writable?(:clients)
    return [:unprocessable_entity, 'not_enabled'] unless Crmzeus::CustomerSync.enabled?(Current.account)
    return if Crmzeus::IncomingCustomer.valid_tipo_org?(customer_params)

    [:unprocessable_entity, 'invalid_type', { value: params[:TIPO_ORG] }]
  end

  def locate
    return [nil, nil] if params[:CLIENTE_ID].to_i.zero?

    distributor = access_grant.distributor?
    scope = distributor ? Organizations::Visible.scope(Current.account, access_grant, Current.user) : Current.account.organizations
    Crmzeus::IncomingCustomerLocator.new(Current.account, customer_params, scope: scope, create: !distributor).call
  end

  def customer_params
    params.permit(*Crmzeus::IncomingCustomer::FIELDS).to_h
  end

  def fail_with(status, key, args = {})
    render json: { error: true, message: I18n.t("organizations.crmzeus_incoming.#{key}", **args) }, status: status
  end
end
