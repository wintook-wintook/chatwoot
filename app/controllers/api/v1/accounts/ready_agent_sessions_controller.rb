# frozen_string_literal: true

# El agente listo en una conversación: «Atendida por Sofi» con Pausar / Reanudar.
# GET   /ready_agent_sessions?conversation_id=   la plática viva o la última (o nada)
# PATCH /ready_agent_sessions/:id/pause | resume | cancel_follow_up (no más recordatorios: Motor2::FollowUp)
# POST  /ready_agent_sessions/take { conversation_id }   «La atiendo yo» (Conversations::TakeFromAi)
# Desde §11.14.5 los agentes de función (motor 2.0) atienden con un contact_tracking: su id viaja
# como «t<id>». Las sesiones de antes (ready_agent_sessions) se siguen viendo mientras existan.
class Api::V1::Accounts::ReadyAgentSessionsController < Api::V1::Accounts::BaseController
  TRACKING = /\At(\d+)\z/

  def index
    conversation = visible_conversations.find_by(display_id: params[:conversation_id])
    tracking = conversation && function_trackings.where(conversation_id: conversation.id).order(:id).last
    return render json: { session: tracking_json(tracking) } if tracking

    session = conversation && ReadyAgentSession.where(conversation_id: conversation.id).order(:id).last
    render json: { session: session && session_json(session) }
  end

  def pause
    change(:pause)
  end

  def resume
    change(:resume)
  end

  # «La atiendo yo» (2026-12-18): POST /ready_agent_sessions/take { conversation_id } — pausa a la IA y te la asigna.
  def take
    conversation = visible_conversations.find_by!(display_id: params[:conversation_id])
    return render json: { error: I18n.t('take_from_ai.forbidden') }, status: :forbidden unless can_take?(conversation)

    paused = Conversations::TakeFromAi.new(conversation, current_user).call
    render json: { paused: paused, assignee_id: current_user.id }
  end

  def cancel_follow_up
    tracking = function_trackings.find(params[:id].to_s[TRACKING, 1])
    return render_access_denied unless visible_conversations.exists?(id: tracking.conversation_id)

    Motor2::FollowUp.cancel!(tracking)
    render json: { session: tracking_json(tracking.reload) }
  end

  private

  def visible_conversations
    access_grant.conversations(Current.account.conversations)
  end

  # Tomarla sin dueño pide «tomar las sin asignar»; quitársela a otro, «asignar a otra persona».
  def can_take?(conversation)
    return true if access_grant.admin? || conversation.assignee_id == current_user.id

    conversation.assignee_id.nil? ? access_grant.can?(:take_unassigned) : access_grant.can?(:reassign)
  end

  def function_trackings
    ContactTracking.where(account_id: Current.account.id).joins(:tracking_template)
                   .where(tracking_templates: { agent_function: Motor2::Functions::CLASSES.keys })
  end

  def change(action)
    id = params[:id].to_s[TRACKING, 1]
    return change_tracking(function_trackings.find(id), action) if id

    session = Current.account.ready_agent_sessions.find(params[:id])
    return render_access_denied unless visible_conversations.exists?(id: session.conversation_id)

    action == :pause ? session.pause!(by: current_user) : session.resume!(by: current_user)
    render json: { session: session_json(session.reload) }
  end

  # Pausado = lo atiende una persona; al reanudar vuelve a contestar (sin intentos). Se pausa lo mismo que el modelo
  # (ContactTracking#can_pause?: pendiente, programado o activo; la pantalla los enseña a los tres como «activo»).
  # Si no se puede, 422 con el motivo (antes el clic no hacía nada).
  def change_tracking(tracking, action)
    return render_access_denied unless visible_conversations.exists?(id: tracking.conversation_id)

    error = action == :pause ? pause_tracking(tracking) : resume_tracking(tracking)
    return render(json: { error: error }, status: :unprocessable_entity) if error

    render json: { session: tracking_json(tracking.reload) }
  end

  def pause_tracking(tracking)
    return 'El agente ya terminó con esta plática: no hay nada que pausar.' unless tracking.can_pause?

    tracking.pause! ? nil : 'No se pudo pausar el agente.'
  end

  def resume_tracking(tracking)
    return 'El agente no está pausado.' unless tracking.paused?

    tracking.update!(status: 'active', paused_at: nil)
    nil
  end

  def tracking_json(tracking)
    template = tracking.tracking_template
    result = Motor2::Functions::AgentJson.result_of(tracking.status, tracking.outcome)
    status = result == 'live' ? 'active' : result || tracking.status
    status = 'paused' if tracking.paused? && result != 'handed_off'
    state = tracking.motor2_state.to_h
    { id: "t#{tracking.id}", status: status, outcome: tracking.outcome, answers: state['answers'].to_h, updated_at: tracking.updated_at,
      agent: { id: template.id, name: template.name, kind: template.agent_function }, log: [],
      campaign: tracking.tracking_campaign && { id: tracking.tracking_campaign_id, name: tracking.tracking_campaign.name },
      next_touch: Motor2::FollowUp.next_touch(tracking) }
  end

  def session_json(session)
    session.slice(:id, :status, :outcome, :answers, :updated_at)
           .merge(agent: session.ready_agent.slice(:id, :name, :kind), log: Array(session.log).last(10))
  end
end
