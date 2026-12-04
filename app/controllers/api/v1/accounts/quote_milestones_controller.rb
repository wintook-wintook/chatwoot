# frozen_string_literal: true

# Plan-Organizador-Sectores F1.6 (C-HITOS) — el esquema de cobro de una cotización. Solo con la capacidad «milestones».
#   GET   /quotes/:quote_id/milestones                { milestones: [...], templates: [...], total }
#   PUT   /quotes/:quote_id/milestones                { milestones: [{ id?, label, percent | amount, due_kind, due_on }] }
#                                                      o { template: 'half' | 'three' } (reemplaza los que no han vencido)
#   POST  /quotes/:quote_id/milestones/:id/due        «Cobrar ahora» (avisa al cliente y entra a Cobranza)
#   POST  /quotes/:quote_id/milestones/:id/pay        «Pagado»
class Api::V1::Accounts::QuoteMilestonesController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :set_quote
  before_action :set_milestone, only: %i[due pay]

  def index
    Quotes::Milestones.sync_paid(Current.account)
    render_list
  end

  def update
    return render_error('cerrada') if @quote.lost? || @quote.cancelled?

    rows = params[:template].present? ? Quotes::Milestones.template(params[:template]) : milestone_rows
    Quotes::Milestones.save!(@quote, rows)
    render_list
  rescue ActiveRecord::RecordInvalid => e
    render_error(e.record.errors.full_messages.join(', '))
  end

  def due
    return render_error('aceptada') unless @quote.won?

    Quotes::Milestones.due!(@milestone, actor: current_user)
    render_list
  end

  def pay
    Quotes::Milestones.pay!(@milestone)
    render_list
  end

  private

  def require_capability
    render json: { error: 'capability' }, status: :forbidden unless Current.account.capability?(:milestones)
  end

  def set_quote
    @quote = access_grant.quotes(Current.account.quotes).find(params[:quote_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'not_found' }, status: :not_found
  end

  def set_milestone
    @milestone = @quote.milestones.find(params[:id])
  end

  def milestone_rows
    params.permit(milestones: %i[id label percent amount due_kind due_on]).to_h.fetch('milestones', [])
  end

  def render_list
    @quote.milestones.reload
    render json: { milestones: @quote.milestones.map { |m| Quotes::Milestones.json(m) }, total: @quote.total.to_f,
                   currency: @quote.currency, templates: Quotes::Milestones::TEMPLATES.keys, status: @quote.status }
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end
end
