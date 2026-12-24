# Investigador de soporte · F7 (docs/soporte_eficiente_plan.md §6): «Investigar» en un caso de soporte. Solo en la cuenta de Kontrolya.
#   GET  …/case_tickets/:case_ticket_id/investigation   ¿se puede?, y cómo va la última
#   POST …/case_tickets/:case_ticket_id/investigation   empieza una (en segundo plano; deja una nota interna)
class Api::V1::Accounts::CaseInvestigationsController < Api::V1::Accounts::BaseController
  before_action :set_ticket

  def show
    render json: { available: SupportInvestigation.available_for?(@ticket) && writable?, investigation: state(last) }
  end

  def create
    return render_access_denied unless writable?
    return render json: { error: I18n.t('support.investigator.errors.closed') }, status: :unprocessable_entity if @ticket.frozen_for_edit?

    investigation = SupportInvestigation.start!(case_ticket: @ticket, requested_by: current_user)
    Support::InvestigateJob.perform_later(investigation)
    render json: { available: true, investigation: state(investigation) }, status: :created
  rescue Support::Investigator::Denied, Support::Investigator::LimitReached, Support::Investigator::NotReady => e
    render json: { error: I18n.t("support.investigator.errors.#{Support::Investigator::REASONS.fetch(e.class.name)}") }, status: :unprocessable_entity
  end

  private

  def set_ticket
    @ticket = account_case_tickets.find(params[:case_ticket_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Ticket no encontrado' }, status: :not_found
  end

  def writable? = access_grant.case_writable?(@ticket)
  def last = SupportInvestigation.where(case_ticket_id: @ticket.id).order(:id).last

  def state(investigation)
    return unless investigation

    { id: investigation.id, status: investigation.live_status, steps: investigation.steps_count, created_at: investigation.created_at,
      error: (I18n.t("support.investigator.errors.#{investigation.stop_reason || 'failed'}") if investigation.live_status == 'stopped') }
  end
end
