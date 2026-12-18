class Api::V1::Accounts::Contacts::BaseController < Api::V1::Accounts::BaseController
  before_action :ensure_contact

  private

  def ensure_contact
    @contact = Current.account.contacts.find(params[:contact_id])
    # Con Clientes en «solo lo suyo», lo de un contacto ajeno no abre (2026-12-15).
    render_access_denied unless access_grant.contact_visible?(@contact)
  end
end
