# Agente de soporte · F23 (docs/agente_soporte_plan.md §10.2, D17a–D17b): «Arreglar» y «Deshacer» de una tarjeta del
# chat del Centro de ayuda de Dali. Solo con la sesión del panel (el visitante es un usuario del sistema) y en una
# respuesta de SU plática. Del navegador solo llegan el id de la tarjeta y la opción elegida: la ficha de un solo uso y
# la empresa están guardadas en la respuesta (fix_proposals) y nunca salieron. Lo demás lo hace lo mismo que en el panel
# (Assistant::SupportFixRunner): permiso de la pantalla, el problema sigue, transacción, bitácora («portal»), 24 h.
#   POST /hc/:slug/chat/messages/:id/fixes/:fix_id/confirm   { choice?, tz? }
#   POST /hc/:slug/chat/messages/:id/fixes/:fix_id/undo
class Public::Api::V1::Portals::ChatFixesController < Public::Api::V1::Portals::ChatsController
  def confirm
    proposal = find_fix('pending')
    return if performed?

    payload = proposal['payload'].merge('choice' => params[:choice].to_s.presence).compact
    save_fix(proposal, 'status' => 'done', 'result' => executor(proposal).call('support_fix', payload))
  rescue Assistant::Executor::Refused, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def undo
    proposal = find_fix('done')
    return if performed?

    result = executor(proposal).call('support_fix_undo', { 'fix_log_id' => proposal.dig('result', 'fix_log_id') })
    save_fix(proposal, 'result' => proposal['result'].merge(result))
  rescue Assistant::Executor::Refused => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def chat_message
    @chat_message ||= visitor_answer&.then { |message| message.support? ? message : nil }
  end

  def find_fix(status)
    return render(json: { error: 'identify' }, status: :unauthorized) unless support_user

    proposal = chat_message&.fix_proposals.to_a.find { |fix| fix['id'] == params[:fix_id].to_s }
    return render(json: { error: 'not_found' }, status: :not_found) unless proposal && proposal['status'] == status

    proposal
  end

  # Con la empresa en la que se revisó y los permisos que la persona tiene ahí HOY.
  def executor(proposal)
    member = support_user.account_users.includes(:account).find_by(account_id: proposal['account_id'])
    raise Assistant::Executor::Refused, 'Ya no tienes acceso a esa empresa.' unless member&.account&.active?

    Assistant::Executor.new(account: member.account, user: support_user, grant: Access::Grant.for(member),
                            zone: ActiveSupport::TimeZone[params[:tz].to_s] || Time.zone)
  end

  def save_fix(proposal, changes)
    fixes = chat_message.fix_proposals.map { |fix| fix['id'] == proposal['id'] ? fix.merge(changes) : fix }
    chat_message.update!(fix_proposals: fixes)
    render json: { fix: fixes.find { |fix| fix['id'] == proposal['id'] }.except('payload', 'account_id') }
  end
end
