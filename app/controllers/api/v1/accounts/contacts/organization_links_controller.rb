# Un contacto en varias organizaciones (2026-12-09): las otras organizaciones con las que trabaja, con su papel.
# Lo cambia quien puede ver el contacto (como editar el contacto).
#
#   POST   /contacts/:contact_id/organization_links        { organization_id, role }
#   PATCH  /contacts/:contact_id/organization_links/:id    { role }
#   DELETE /contacts/:contact_id/organization_links/:id
#   → { related_organizations: [{ id, organization_id, name, role }] }
class Api::V1::Accounts::Contacts::OrganizationLinksController < Api::V1::Accounts::Contacts::BaseController
  before_action :ensure_visible

  def create
    organization = Current.account.organizations.find(params[:organization_id])
    @contact.contact_organizations.create!(account: Current.account, organization: organization, role: params[:role])
    render_links
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  def update
    link.update!(role: params[:role])
    render_links
  end

  def destroy
    link.destroy!
    render_links
  end

  private

  def link = @contact.contact_organizations.find(params[:id])

  def ensure_visible
    render_access_denied unless access_grant.contacts(Current.account.contacts).exists?(id: @contact.id)
  end

  def render_links
    links = @contact.contact_organizations.reload.includes(:organization).order(:id)
    rows = links.map { |l| { id: l.id, organization_id: l.organization_id, name: l.organization.name, role: l.role } }
    render json: { related_organizations: rows }
  end
end
