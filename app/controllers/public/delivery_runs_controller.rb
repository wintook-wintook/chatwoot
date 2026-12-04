# frozen_string_literal: true

# Venta en ruta: la liga del chofer (/reparto/:token), sin usuario. Ve sus entregas del reparto en orden y en cada una
# marca entregado, parcial o devolución, con quién recibió y el cobro (efectivo, transferencia o a crédito). Con la
# capacidad apagada o el reparto ya liquidado, la liga ya no deja cambiar nada.
class Public::DeliveryRunsController < PublicController
  layout 'public_document'

  before_action :set_run
  around_action :use_account_locale

  # Con chofer, su liga fija (la que funciona sin señal); sin chofer, esta página.
  def show
    return redirect_to(public_driver_path(RouteSales::DriverLink.token_for!(@run.driver))) if @run.driver && @run.open?

    @stops = @run.stops.includes(quote: :contact)
  end

  def update
    stop = @run.stops.find(params[:stop_id])
    RouteSales::Runs.mark!(stop, params.permit(:status, :collected, :payment_method, :received_by, :note, :signature)
                                       .to_h.symbolize_keys)
    redirect_to public_delivery_run_path(params[:token], anchor: "entrega-#{stop.id}")
  rescue ArgumentError => e
    redirect_to public_delivery_run_path(params[:token]), alert: e.message
  end

  private

  def set_run
    @run = DeliveryRun.includes(:account, :driver, :customer_asset).find_by!(token: params[:token])
    @account = @run.account
    raise ActiveRecord::RecordNotFound unless @account.capability?(:route_sales)
  end

  def use_account_locale(&)
    I18n.with_locale(@account&.locale.presence || I18n.default_locale, &)
  end
end
