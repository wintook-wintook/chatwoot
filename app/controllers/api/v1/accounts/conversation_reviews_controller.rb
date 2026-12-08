# frozen_string_literal: true

# Informes › Análisis de conversaciones (2026-12-07): el del equipo, el de una persona y comparar al equipo, con
# enfoque Ventas / Atención a clientes / Soporte. Quien ve Mi negocio elige a cualquiera; los demás, solo sus
# conversaciones (Cases::Ai::ReviewAccess). Cuesta tokens: solo a pedido.
#
#   GET  conversation_reviews/options  → { manager:, people: [{ id, name }], self_id:, compare_plan: [{ name, count }] }
#   GET  conversation_reviews/unattended { user_id } → «Sin atender ahora» (Reports::UnattendedList), al momento y sin IA.
#        Quien no ve Mi negocio solo ve las suyas.
#   POST conversation_reviews { mode: team|user|compare, user_id, focus, from, to, sample_size } → { analysis: … }
class Api::V1::Accounts::ConversationReviewsController < Api::V1::Accounts::BaseController
  def options
    access = Cases::Ai::ReviewAccess.new(Current.account, current_user)
    plan = access.manager? ? Cases::Ai::TeamReview.new(account: Current.account).plan(range: range, limit: limit) : []
    render json: { manager: access.manager?, people: access.people, self_id: current_user.id,
                   compare_plan: plan.map { |user, count| { name: user.available_name, count: count } } }
  end

  def unattended
    access = Cases::Ai::ReviewAccess.new(Current.account, current_user)
    assignee_id = access.manager? ? params[:user_id].presence&.to_i : current_user.id
    render json: Reports::UnattendedList.new(Current.account, assignee_id: assignee_id).call
  end

  def create
    mode = params[:mode].to_s
    user_id = mode == 'user' ? (params[:user_id].presence || current_user.id).to_i : nil
    refusal = Cases::Ai::ReviewAccess.new(Current.account, current_user).refusal(mode, user_id)
    return render(json: { error: refusal }, status: :unprocessable_entity) if refusal

    analysis = run(mode, user_id)
    return render(json: { analysis: analysis }) if analysis

    render json: { error: 'No se pudo analizar. Intenta de nuevo.' }, status: :unprocessable_entity
  end

  private

  def run(mode, user_id)
    focus = params[:focus]
    case mode
    when 'user'
      user = Current.account.users.find(user_id)
      Cases::Ai::SellerReview.new(account: Current.account).review(user: user, range: range, limit: limit, focus: focus)
    when 'compare' then Cases::Ai::TeamReview.new(account: Current.account).review(range: range, limit: limit, focus: focus)
    else Cases::Ai::ConversationAnalyst.new(account: Current.account).analyze(range: range, limit: limit, focus: focus)
    end
  end

  def range
    from, to = params.values_at(:from, :to)
    from.present? && to.present? ? Time.zone.at(from.to_i)..Time.zone.at(to.to_i) : nil
  end

  def limit = Cases::Ai::ConversationAnalyst.limit(params[:sample_size])
end
