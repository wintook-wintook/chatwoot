# frozen_string_literal: true

# CrmZeus E3 — manda el cliente o el prospecto (2026-12-19) a Kontrolya CRM Administrativo (CRMZeus) después de guardarlo
# en Wintook: el formulario lo llama al terminar (organización + domicilio) y la ficha para «Reintentar». Alta si no está
# ligado, si no actualización.
#   POST /organizations/:organization_id/crmzeus_sync
#     → 200 { synced: true, key, crmzeus: {…}, crmzeus_notes: […] }  (synced: false si no hay integración)
#     → 422 { error, crmzeus: {…} }                                  (lo de Wintook ya quedó guardado; queda crmzeus_error)
class Api::V1::Accounts::OrganizationCrmzeusController < Api::V1::Accounts::BaseController
  before_action :set_organization
  before_action -> { render_access_denied unless access_grant.writable?(:clients) }

  def create
    notes = Crmzeus::CustomerSync.on_save(@organization)
    render json: link_json.merge(synced: !notes.nil?, crmzeus_notes: notes.presence).compact
  rescue Crmzeus::Client::Error => e
    render json: link_json.merge(error: e.user_message('organizations.errors.crmzeus_save')),
           status: :unprocessable_entity
  end

  private

  def set_organization
    @organization = Organizations::Visible.scope(Current.account, access_grant, Current.user).find(params[:organization_id])
  end

  def link_json
    @organization.reload
    { key: @organization.key, crmzeus: @organization.slice(:crmzeus_id, :crmzeus_synced_at, :crmzeus_error) }
  end
end
