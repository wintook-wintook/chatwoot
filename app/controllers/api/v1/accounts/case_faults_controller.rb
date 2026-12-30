# Fallas conocidas · K5 (docs/dali_fallas_conocidas_plan.md): el recuadro «Falla nuestra» en la ficha del caso. Solo en la cuenta de Kontrolya.
#   GET   …/case_tickets/:case_ticket_id/fault          en qué va, a cuántos les pasó y el aviso que se propone (available: false si no es una)
#   PATCH …/case_tickets/:case_ticket_id/fault          { workaround }        la confirma, con qué hacer mientras
#   POST  …/case_tickets/:case_ticket_id/fault/notice   { text, published }   avisa que ya quedó, a quien falte
# Cerrado el caso también se puede avisar: cerrar no avisa.
class Api::V1::Accounts::CaseFaultsController < Api::V1::Accounts::BaseController
  before_action :set_ticket
  before_action :check_writable, only: %i[update send_notice]
  rescue_from Support::KnownFault::Error, Support::FaultNotice::Error, with: :render_reason

  def show = render(json: state)

  def update
    Support::KnownFault.new(@ticket).confirm!(workaround: params[:workaround], by: current_user)
    render json: state
  end

  # Rails reserva «notice» y no lo toma como acción.
  def send_notice
    published = ActiveModel::Type::Boolean.new.cast(params[:published])
    sent = fault_notice.send!(text: params[:text], published: published, by: current_user)
    render json: state.merge(sent: sent)
  end

  private

  def set_ticket
    @ticket = account_case_tickets.find(params[:case_ticket_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Ticket no encontrado' }, status: :not_found
  end

  def check_writable
    return render_access_denied unless writable?

    render json: { error: I18n.t('support.fault_notice.not_a_fault') }, status: :unprocessable_entity unless fault_notice.available?
  end

  def writable? = access_grant.case_writable?(@ticket)
  def fault_notice = Support::FaultNotice.new(@ticket)
  def render_reason(error) = render(json: { error: error.message }, status: :unprocessable_entity)

  def state
    return { available: false } unless fault_notice.available?

    known = Support::KnownFault.new(@ticket)
    { available: true, writable: writable?, state: known.state, fixed_at: known.fixed_at, confirmed: known.confirmed?,
      workaround: known.workaround.to_s, suggested_text: fault_notice.suggested_text }.merge(fault_notice.summary)
  end
end
