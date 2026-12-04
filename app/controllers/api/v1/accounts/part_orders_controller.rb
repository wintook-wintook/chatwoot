# Plan-Servicio-Taller-Equipos T4 — refacciones pedidas de una orden.
#
#   POST   /case_tickets/:case_ticket_id/part_orders        { part_order: { description, catalog_item_id, quantity,
#                                                             supplier, unit_cost, expected_on } }
#   PATCH  /case_tickets/:case_ticket_id/part_orders/:id    lo mismo · { part_order: { status: 'arrived' } } la marca
#                                                           como llegada (Workshop::Parts.arrive!)
#   DELETE /case_tickets/:case_ticket_id/part_orders/:id
# Todas responden el panel de taller completo (Workshop::OrderJson).
class Api::V1::Accounts::PartOrdersController < Api::V1::Accounts::BaseController
  FIELDS = %i[description catalog_item_id quantity supplier unit_cost expected_on].freeze

  before_action :set_order
  before_action :set_part, only: %i[update destroy]

  def create
    part = @order.part_orders.new(part_params.merge(account: Current.account, user: current_user))
    part.description = part.catalog_item&.name if part.description.blank?
    part.unit_cost ||= part.catalog_item&.cost
    part.save ? render_panel(:created) : render_errors(part)
  end

  def update
    status = params.dig(:part_order, :status).to_s
    if status == 'arrived'
      Workshop::Parts.arrive!(@part, actor: current_user)
    elsif status == 'cancelled'
      @part.update!(status: :cancelled)
    else
      return render_errors(@part) unless @part.update(part_params)
    end
    render_panel
  end

  def destroy
    @part.destroy!
    render_panel
  end

  private

  def set_order
    @order = account_case_tickets.find(params[:case_ticket_id])
    render json: { error: 'Orden cerrada' }, status: :unprocessable_entity if @order.frozen_for_edit?
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Orden no encontrada' }, status: :not_found
  end

  def set_part
    @part = @order.part_orders.find(params[:id])
  end

  def part_params
    data = params.require(:part_order).permit(*FIELDS)
    data[:catalog_item_id] = Current.account.catalog_items.where(id: data[:catalog_item_id]).pick(:id) if data[:catalog_item_id].present?
    data
  end

  def render_panel(status = :ok)
    render json: Workshop::OrderJson.new(@order.reload).call, status: status
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
