# frozen_string_literal: true

# Organizaciones para el rol «Distribuidor» (2026-12-03, ver Distributors): no convierte a cliente, no importa,
# exporta ni aplica sugerencias; lo que crea queda suyo y como prospecto; no cambia condición de pago, crédito,
# tarifa ni responsable.
module DistributorOrganizationRules
  extend ActiveSupport::Concern

  private

  def reject_distributor
    render_access_denied if access_grant.distributor?
  end

  # La etapa la elige quien crea; el distribuidor la crea suya y como prospecto.
  def distributor_owns(organization)
    return organization.stage = params[:stage] if Organization.stages.key?(params[:stage].to_s) && !access_grant.distributor?

    organization.owner_id = Current.user.id if access_grant.distributor?
  end

  def distributor_safe(permitted)
    return permitted unless access_grant.distributor?

    ActionController::Parameters.new(Distributors.organization_params(permitted)).permit!
  end
end
