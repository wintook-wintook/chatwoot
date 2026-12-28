# frozen_string_literal: true

# GET motor2_campaigns/:id/contacts_csv?group=…&error=… — «Descargar lista» de un grupo de Resultados: todos, sin el tope
# de la pantalla (TrackingCampaigns::GroupContacts). Pide la acción «exportar», como la exportación de contactos.
class Api::V1::Accounts::Motor2Campaigns::ContactsCsvsController < Api::V1::Accounts::BaseController
  def show
    return render_access_denied unless access_grant.can?(:export)

    campaign = Current.account.tracking_campaigns.where(engine: '2').find(params[:id])
    csv = TrackingCampaigns::GroupContacts.new(campaign, params[:group], error: params[:error]).csv
    send_data csv, filename: 'contactos.csv', type: 'text/csv; charset=utf-8'
  end
end
