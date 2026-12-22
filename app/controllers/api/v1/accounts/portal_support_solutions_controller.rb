# Agente de soporte · F12 (docs/agente_soporte_plan.md §7, D12): pantalla «Soluciones» del Centro de ayuda de Dali.
# Lo que Dali aprendió de los problemas resueltos: aprobar (y corregir el texto), descartar y ver cuántas veces
# funcionó. Solo en el portal de Dali y solo para un administrador de su cuenta (SupportSolution.reviewer?).
#   GET   …/portals/:portal_id/support_solutions?view=pending|review|approved|discarded&page=
#   PATCH …/portals/:portal_id/support_solutions/:id   { decision: approve|discard|save, title, steps }
#         save corrige el texto de una aprobada sin cambiarle el estado.
#   GET   …?view=fixes   F21 (D16e): la bitácora de lo que Dali arregló con botón (SupportFixLog), las más nuevas primero.
class Api::V1::Accounts::PortalSupportSolutionsController < Api::V1::Accounts::BaseController
  VIEWS = %w[pending review approved discarded].freeze
  PER_PAGE = 25

  before_action :portal
  before_action :check_reviewer

  def index
    return render(json: fixes_page) if params[:view] == 'fixes'

    view = params[:view].presence_in(VIEWS) || 'pending'
    scope = SupportSolution.where(status: view).order(order_for(view))
    render json: { payload: scope.includes(:reviewed_by).offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |solution| row(solution) },
                   meta: { view: view, total: scope.count, per_page: PER_PAGE,
                           counts: counts } }
  end

  def update
    solution = SupportSolution.find(params[:id])
    case params[:decision]
    when 'approve' then solution.approve!(by: Current.user, title: params[:title], steps: params[:steps])
    when 'discard' then solution.discard!(by: Current.user)
    when 'save' then save_text!(solution)
    else return render(json: { error: 'decision' }, status: :unprocessable_entity)
    end
    render json: row(solution.reload)
  rescue ActiveRecord::RecordInvalid, ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def counts = SupportSolution.where(status: VIEWS).group(:status).count.merge('fixes' => SupportFixLog.count)
  def page = [params[:page].to_i, 1].max

  def fixes_page
    scope = SupportFixLog.order(id: :desc)
    { payload: scope.includes(:account, :user).offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |log| fix_row(log) },
      meta: { view: 'fixes', total: scope.count, per_page: PER_PAGE, counts: counts } }
  end

  def fix_row(log)
    { id: log.id, fix_key: log.fix_key, finding_code: log.finding_code, account: log.account&.name, user: log.user&.name,
      before: log.before, after: log.after, source: log.source, session_id: log.support_session_id,
      created_at: log.created_at.to_i, undone_at: log.undone_at&.to_i }
  end

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_reviewer
    return if @portal.dali_portal? && SupportSolution.reviewer?(Current.user)

    render json: { error: 'Solo un administrador de Kontrolya revisa las soluciones.' }, status: :forbidden
  end

  # Por revisar: las más nuevas; aprobadas: las que más funcionan.
  def order_for(view)
    view == 'approved' ? 'worked_count - failed_count DESC, worked_count DESC, id DESC' : { created_at: :desc }
  end

  def save_text!(solution)
    raise ArgumentError, 'Solo se corrige el texto de una aprobada; las demás se aprueban.' unless solution.status == 'approved'

    solution.approve!(by: Current.user, title: params[:title], steps: params[:steps])
  end

  def row(solution)
    session = solution.support_sessions.order(:id).first
    { id: solution.id, status: solution.status, source: solution.source, topic: solution.topic, codes: solution.codes,
      title: solution.title, steps: solution.steps, worked: solution.worked_count, failed: solution.failed_count,
      companies: solution.accounts_count, problem: session&.problem, case_ticket_id: session&.case_ticket_id,
      last_suggested_at: solution.last_suggested_at&.to_i, created_at: solution.created_at.to_i,
      reviewed_by: solution.reviewed_by&.name, reviewed_at: solution.reviewed_at&.to_i }
  end
end
