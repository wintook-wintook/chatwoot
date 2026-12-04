# frozen_string_literal: true

# Plan-Organizador-Sectores F1.4 (C-COMPRAS) — pedidos al proveedor de una venta (oportunidad o caso con cotización
# ganada). Solo con la capacidad «purchases». El taller usa los suyos (PartOrdersController).
#   GET    /case_tickets/:case_ticket_id/purchase_orders       el panel (Purchases::Orders.panel)
#   POST   /case_tickets/:case_ticket_id/purchase_orders       { purchase_order: { description, catalog_item_id, quantity,
#                                                                supplier, unit_cost, expected_on } }
#   PATCH  /case_tickets/:case_ticket_id/purchase_orders/:id   lo mismo · { purchase_order: { status: 'arrived' | 'cancelled' } }
#   DELETE /case_tickets/:case_ticket_id/purchase_orders/:id
class Api::V1::Accounts::PurchaseOrdersController < Api::V1::Accounts::BaseController
  FIELDS = %i[description catalog_item_id quantity supplier unit_cost expected_on].freeze

  before_action :require_capability
  before_action :set_ticket
  before_action :set_part, only: %i[update destroy]

  def index
    render_panel
  end

  def create
    part = @ticket.part_orders.new(part_params.merge(account: Current.account, user: current_user,
                                                     quote: Purchases::Orders.won_quote(@ticket)))
    part.description = part.catalog_item&.name if part.description.blank?
    part.unit_cost ||= part.catalog_item&.cost
    part.save ? render_panel(:created) : render_errors(part)
  end

  def update
    case params.dig(:purchase_order, :status).to_s
    when 'arrived' then Purchases::Orders.arrive!(@part, actor: current_user)
    when 'cancelled' then @part.update!(status: :cancelled)
    else return render_errors(@part) unless @part.update(part_params)
    end
    render_panel
  end

  def destroy
    @part.destroy!
    render_panel
  end

  private

  def require_capability
    render json: { error: 'capability' }, status: :forbidden unless Current.account.capability?(:purchases)
  end

  def set_ticket
    @ticket = account_case_tickets.find(params[:case_ticket_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'not_found' }, status: :not_found
  end

  def set_part
    @part = @ticket.part_orders.find(params[:id])
  end

  def part_params
    data = params.require(:purchase_order).permit(*FIELDS)
    data[:catalog_item_id] = Current.account.catalog_items.where(id: data[:catalog_item_id]).pick(:id) if data[:catalog_item_id].present?
    data
  end

  def render_panel(status = :ok)
    render json: Purchases::Orders.panel(@ticket.reload), status: status
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
