# frozen_string_literal: true

# ================================================================================
# Plan-Agenda — tareas de captura rápida: sin caso, solo en Kontrolya. Con contacto u
# organización se ven en su ficha; sin nada, solo en Mi día del responsable. Las que
# llevan caso se crean por el caso (case_tasks) y las de hora, por agenda_items.
# POST   /quick_tasks
# PATCH  /quick_tasks/:id
# DELETE /quick_tasks/:id
# POST   /quick_tasks/:id/link_case  { case_ticket_id } — la liga a un caso abierto: desde ahí vive en el caso
#        (su actividad, sus tareas); deja de ir con contacto u organización propios (los del caso mandan).
# ================================================================================
class Api::V1::Accounts::QuickTasksController < Api::V1::Accounts::BaseController
  include CancelAndDeleteGuard # cancelar con motivo; borrar solo errores de captura
  include ItemConversionActions # pasarla a la agenda
  include TaskReportGuard

  before_action :set_task, only: %i[update destroy cancel schedule link_case] # rubocop:disable Rails/LexicallyScopedActionFilter -- schedule/to_task: ItemConversionActions
  before_action :lock_closed_task, only: :update # concluida o cancelada: solo reabrirla

  def create
    task = CaseTask.new(task_attrs.merge(client).merge(account: Current.account, requester: current_user))
    task.assignee ||= current_user
    task.save!
    render json: { case_task: task_json(task) }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages }, status: :unprocessable_entity
  end

  def update
    return if !@task.done? && params[:status].to_s == 'done' && missing_task_report?(@task)

    if @task.update(task_attrs)
      render json: { case_task: task_json(@task) }
    else
      render json: { error: @task.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def link_case
    return render json: { error: 'Solo una tarea pendiente se puede ligar a un caso' }, status: :unprocessable_entity unless @task.pending?

    ticket = account_case_tickets.where.not(status: CaseTicket::CLOSED_STATUSES).find_by(id: params[:case_ticket_id])
    return render json: { error: 'Ese caso no está abierto' }, status: :unprocessable_entity if ticket.nil? || ticket.frozen_for_edit?

    @task.update!(case_ticket: ticket, contact_id: nil, organization_id: nil,
                  sequence: (ticket.case_tasks.maximum(:sequence) || 0) + 1, position: ticket.case_tasks.count)
    render json: { case_task: task_json(@task).merge(case_ticket_id: ticket.id, folio: ticket.folio) }
  end

  def cancel
    return unless run_cancellation(@task)

    render json: { ok: true, status: @task.reload.status }
  end

  def destroy
    return if delete_restricted?(@task, @task.requester_id)

    @task.destroy
    head :no_content
  end

  private

  def set_task
    @task = Current.account.case_tasks.without_case.find(params[:id])
    render_access_denied if access_grant.own?(:agenda) && [@task.assignee_id, @task.requester_id].exclude?(current_user.id)
  end

  def client
    { contact: (access_grant.contacts(Current.account.contacts).find(params[:contact_id]) if params[:contact_id].present?),
      organization: (Current.account.organizations.find(params[:organization_id]) if params[:organization_id].present?) }
  end

  def task_attrs
    attrs = params.permit(:title, :description, :status, :priority, :due_at, :planned_on, :estimated_minutes, :assignee_id)
    attrs[:assignee_id] = Current.account.users.where(id: attrs[:assignee_id]).pick(:id) if attrs.key?(:assignee_id)
    attrs
  end

  def task_json(task)
    task.slice(:id, :sequence, :title, :status, :due_at, :planned_on, :assignee_id, :contact_id, :organization_id)
  end
end
