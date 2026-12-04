# frozen_string_literal: true

# Informes › Venta en ruta: efectividad por vendedor y repartos por chofer (RouteSales::Report). Quien ve Informes.
#   GET /route_sales_report?from=&to=
class Api::V1::Accounts::RouteSalesReportsController < Api::V1::Accounts::BaseController
  include RouteSalesAccess

  def show
    return render_access_denied unless manager? || access_grant.allowed?(:reports)

    from = parse_date(params[:from], Time.zone.today.beginning_of_month)
    to = parse_date(params[:to], Time.zone.today)
    render json: RouteSales::Report.new(Current.account, from: from, to: to).call
  end
end
