class Api::V1::Accounts::BulkActionsController < Api::V1::Accounts::BaseController
  before_action :type_matches?
  before_action :check_conversation_access

  def create
    if type_matches?
      ::BulkActionsJob.perform_later(
        account: @current_account,
        user: current_user,
        params: permitted_params
      )
      head :ok
    else
      render json: { success: false }, status: :unprocessable_entity
    end
  end

  private

  def type_matches?
    ['Conversation'].include?(params[:type])
  end

  def permitted_params
    params.permit(:type, :snoozed_until, ids: [], fields: [:status, :assignee_id, :team_id], labels: [add: [], remove: []])
  end

  # Plan-Roles-Permisos — el lote cumple lo mismo que una por una (el área ya la revisa AccessAreaGuard): solo
  # conversaciones que el rol deja ver y, sin «Asignar a otra persona», solo tomarlas para sí.
  def check_conversation_access
    return if access_grant.admin?

    ids = Array(params[:ids]).map(&:to_s).uniq
    visible = access_grant.conversations(Current.account.conversations).where(display_id: ids)
    return render_access_denied if visible.count < ids.size
    return if assignment_allowed?(visible)

    render json: { error: I18n.t('access_roles.reassign_denied') }, status: :forbidden
  end

  def assignment_allowed?(conversations)
    fields = params[:fields]
    return true unless fields.respond_to?(:key?) && fields.key?(:assignee_id)

    conversations.pluck(:assignee_id).all? { |current| access_grant.assignment_allowed?(current, fields[:assignee_id].presence) }
  end
end
