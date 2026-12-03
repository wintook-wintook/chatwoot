# frozen_string_literal: true

# Migración CRM Zeus F2 — domicilios de una organización (los de CRM Zeus, ahora de la organización de Kontrolya):
# el domicilio (is_primary, solo uno, no se borra) y los consignatarios; uno solo es «para facturar».
#   GET    /organizations/:organization_id/addresses
#   POST   /organizations/:organization_id/addresses        { address: {...} }
#   PATCH  /organizations/:organization_id/addresses/:id
#   DELETE /organizations/:organization_id/addresses/:id
# Ver la ficha deja leerlos; cambiarlos pide poder editar Clientes, como la organización.
class Api::V1::Accounts::OrganizationAddressesController < Api::V1::Accounts::BaseController
  FIELDS = %i[consignee_name street exterior_number interior_number neighborhood town reference city_id postal_code tax_id
              phone phone2 email contact_name is_primary for_billing].freeze

  before_action :set_organization
  before_action :check_write_access, except: :index
  before_action :set_address, only: %i[update destroy]

  def index
    render json: { addresses: addresses.includes(city: { state: :country }).map { |a| Crm::OrganizationJson.address(a) } }
  end

  def create
    address = addresses.new(address_params)
    return render_errors(address) unless address.save

    render json: { address: Crm::OrganizationJson.address(address) }, status: :created
  end

  def update
    return render_errors(@address) unless @address.update(address_params)

    render json: { address: Crm::OrganizationJson.address(@address) }
  end

  def destroy
    return render_errors(@address) unless @address.destroy

    head :ok
  end

  private

  def addresses = @organization.addresses

  def set_organization
    @organization = Organizations::Visible.scope(Current.account, access_grant, Current.user).find(params[:organization_id])
  end

  def set_address
    @address = addresses.find(params[:id])
  end

  def check_write_access
    render_access_denied unless access_grant.writable?(:clients)
  end

  def address_params
    params.require(:address).permit(*FIELDS)
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
