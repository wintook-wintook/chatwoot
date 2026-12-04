# frozen_string_literal: true

# Ventas › Repartos (Venta en ruta y reparto). RouteSales::Runs.
#   GET   /delivery_runs?from=&to=                    los repartos con su resumen
#   POST  /delivery_runs { run_on, asset_id, driver_id, quote_ids: [] }     armar el reparto (quien ve todo Ventas)
#   GET   /delivery_runs/:id                          entregas y resumen
#   PATCH /delivery_runs/:id/stops/:stop_id { status, collected, payment_method, received_by, note }  respaldo del chofer
#   POST  /delivery_runs/:id/send_link                le manda su liga al chofer por WhatsApp
#   POST  /delivery_runs/:id/settle { cash_counted }  liquidar
class Api::V1::Accounts::DeliveryRunsController < Api::V1::Accounts::BaseController
  include RouteSalesAccess

  before_action :require_capturer
  before_action :require_manager, only: %i[create send_link settle]
  before_action :set_run, except: %i[index create]

  def index
    from = parse_date(params[:from], Time.zone.today - 7)
    to = parse_date(params[:to], Time.zone.today + 7)
    runs = Current.account.delivery_runs.where(run_on: from..to).includes(:driver, :customer_asset).order(run_on: :desc, id: :desc)
    render json: { runs: runs.map { |r| run_json(r) } }
  end

  def show
    render json: { run: run_json(@run, stops: true) }
  end

  def create
    run = RouteSales::Runs.create!(Current.account, current_user, params.permit(:run_on, :asset_id, :driver_id, quote_ids: []).to_h.symbolize_keys)
    render json: { run: run_json(run, stops: true) }
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    render_error(e)
  end

  def update_stop
    stop = @run.stops.find(params[:stop_id])
    RouteSales::Runs.mark!(stop, params.permit(:status, :collected, :payment_method, :received_by, :note).to_h.symbolize_keys)
    render json: { run: run_json(@run.reload, stops: true) }
  rescue ArgumentError => e
    render_error(e)
  end

  def send_link
    result = RouteSales::Runs.send_link!(@run, current_user)
    render json: { result: result, url: RouteSales::Runs.url(@run) }
  rescue ArgumentError => e
    render_error(e)
  end

  def settle
    RouteSales::Runs.settle!(@run, cash_counted: params[:cash_counted], by: current_user,
                                   force: ActiveModel::Type::Boolean.new.cast(params[:force]))
    render json: { run: run_json(@run.reload, stops: true) }
  rescue ArgumentError => e
    render_error(e)
  end

  private

  def set_run
    @run = Current.account.delivery_runs.find(params[:id])
  end

  def run_json(run, stops: false)
    json = { id: run.id, run_on: run.run_on, status: run.status, truck: run.customer_asset&.display_name, driver: run.driver&.name,
             sent_at: run.sent_at, url: RouteSales::Runs.url(run), summary: RouteSales::Runs.summary(run),
             driver_id: run.driver_id }
    stops ? json.merge(stops: run.stops.includes(quote: :contact).map { |s| stop_json(s) }) : json
  end

  def stop_json(stop)
    { id: stop.id, position: stop.position, status: stop.status, folio: stop.quote.folio, contact: stop.quote.contact&.name,
      total: stop.quote.total.to_f, collected: stop.collected.to_f, payment_method: stop.payment_method,
      received_by: stop.received_by, note: stop.note, delivered_at: stop.delivered_at }
  end
end
