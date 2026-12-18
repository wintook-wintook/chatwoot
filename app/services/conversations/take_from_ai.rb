# frozen_string_literal: true

# «La atiendo yo» (2026-12-18): una persona toma la conversación que atiende la IA. En un paso:
#   - pausa a quien la atiende: el agente listo o el de la campaña (ContactTracking), una sesión de antes
#     (ReadyAgentSession) y el Seguimiento IA (AiFollowUp); se reanudan desde su renglón;
#   - se la asigna a quien la toma (pasa a su «Mías»);
#   - le quita la marca de campaña, así sale de «No asignadas › En campaña».
#
#   Conversations::TakeFromAi.new(conversation, user).call → cuántos agentes pausó
class Conversations::TakeFromAi
  def initialize(conversation, user)
    @conversation = conversation
    @user = user
  end

  def call
    paused = 0
    Conversation.transaction do
      paused += pause_trackings
      paused += ReadyAgentSession.where(conversation_id: @conversation.id, status: 'active').count { |s| s.pause!(by: @user) }
      paused += AiFollowUp.where(conversation_id: @conversation.id, status: 'active').count { |f| f.pause!(by: @user) }
      @conversation.update!(assignee: @user, additional_attributes: @conversation.additional_attributes.to_h.except('ai_campaign'))
    end
    paused
  end

  private

  def pause_trackings
    ContactTracking.where(conversation_id: @conversation.id, status: Conversations::AiAttendant::TRACKING_LIVE)
                   .count { |tracking| tracking.can_pause? && tracking.pause! }
  end
end
