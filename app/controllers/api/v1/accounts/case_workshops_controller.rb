# Plan-Servicio-Taller-Equipos — lo de taller de una orden (panel «Taller» del detalle del caso):
#
#   GET   /case_tickets/:case_ticket_id/workshop      equipo y su tipo, hoja de recepción (con fotos y firma), lecturas,
#                                                     refacciones, margen, garantía y si viene en garantía
#   POST  /case_tickets/:case_ticket_id/workshop/reading   { value } una lectura del medidor (manual)
class Api::V1::Accounts::CaseWorkshopsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability :workshop
  before_action :set_order

  def show
    render json: Workshop::OrderJson.new(@order).call
  end

  def reading
    asset = @order.customer_asset
    return render(json: { error: I18n.t('workshop.errors.no_equipment') }, status: :unprocessable_entity) unless asset

    reading = EquipmentReading.create!(account: Current.account, customer_asset: asset, case_ticket: @order, user: current_user,
                                       value: params[:value], read_at: Time.current, source: 'manual')
    render json: Workshop::OrderJson.new(@order.reload).call.merge(warning: lower_warning(reading))
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  private

  def lower_warning(reading)
    return unless reading.lower_than_previous?

    I18n.t('workshop.errors.lower_reading', value: reading.value.to_s, previous: reading.previous.value.to_s)
  end

  def set_order
    @order = account_case_tickets.find(params[:case_ticket_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Orden no encontrada' }, status: :not_found
  end
end
