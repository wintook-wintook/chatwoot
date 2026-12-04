# frozen_string_literal: true

# Venta en ruta — la liga fija del chofer (/chofer/:token), sin usuario y pensada para mala señal o sin señal:
#   GET  /chofer/:token          la página (se guarda en el celular con su service worker y abre aunque no haya señal)
#   GET  /chofer/:token/datos    sus repartos abiertos hasta hoy (la página los guarda en el celular)
#   POST /chofer/:token/enviar   { marks: [{ stop_id, status, collected, payment_method, received_by, note }] } (también
#                                vacío: cuenta como «último reporte» del chofer)
#   GET  /chofer/sw.js           el service worker (alcance /chofer/)
# Con «Venta en ruta y reparto» apagada o la liga cambiada, ya no abre.
class Public::DriversController < PublicController
  before_action :set_driver, except: :service_worker
  around_action :use_account_locale, except: :service_worker

  def show
    render layout: false
  end

  def data
    response.headers['Cache-Control'] = 'no-store'
    render json: RouteSales::DriverLink.data(@driver)
  end

  def sync
    marks = Array(params[:marks]).map { |m| m.permit(:stop_id, :status, :collected, :payment_method, :received_by, :note, :marked_at).to_h }
    render json: { results: RouteSales::DriverLink.sync!(@driver, marks) }
  end

  def service_worker
    response.headers['Service-Worker-Allowed'] = '/chofer/'
    response.headers['Cache-Control'] = 'no-cache'
    render template: 'public/drivers/service_worker', layout: false, content_type: 'application/javascript', formats: [:js]
  end

  private

  def use_account_locale(&)
    I18n.with_locale(@driver.account.locale.presence || I18n.default_locale, &)
  end

  def set_driver
    @driver = RouteSales::DriverLink.find(params[:token])
    raise ActiveRecord::RecordNotFound unless @driver&.account&.capability?(:route_sales)
  end
end
