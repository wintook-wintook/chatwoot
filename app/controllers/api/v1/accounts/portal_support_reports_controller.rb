# Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): pestaña «Resultados» del Centro de ayuda de Dali. Los mismos que
# revisan las soluciones (administradores de la cuenta dueña del portal).
#   GET …/portals/:portal_id/support_report?days=7|30|90
class Api::V1::Accounts::PortalSupportReportsController < Api::V1::Accounts::BaseController
  def show
    portal = Current.account.portals.find_by!(slug: params[:portal_id])
    return head(:forbidden) unless portal.dali_portal? && SupportSolution.reviewer?(Current.user)

    render json: Support::OutcomesReport.new(days: params[:days]).call
  end
end
