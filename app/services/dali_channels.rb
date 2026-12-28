# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md): ¿este mensaje es para Dali Soporte?
#   DaliChannels.takes?(message)  lo pregunta Message con cada mensaje entrante, después de los Seguimientos IA y del Motor 2.0
#   DaliChannels.blocker(inbox)   quién más atiende esa bandeja: { kind:, name: } o nil. Manda el otro: nunca contestan dos
# Que sea suyo no quiere decir que conteste: si lo lleva una persona se calla, y tampoco contesta nadie más (DaliChannels::Turn).
module DaliChannels
  WAIT = 8.seconds # por si manda varios seguidos

  module_function

  def portal = Portal.find_by(slug: Assistant::GuidePublisher.portal_slug)

  def takes?(message)
    return false unless message.incoming? && SupportChannelInbox.on?(message.inbox_id)

    ready?(message.inbox) && !followed_up?(message.conversation)
  rescue StandardError => e
    Rails.logger.error("[DaliChannels] #{e.class}: #{e.message}")
    false
  end

  def ready?(inbox)
    dali = portal
    dali.present? && dali.account_id == inbox.account_id && dali.community_enabled?(:chat) && blocker(inbox).nil?
  end

  # Una campaña, una automatización o alguien del equipo le puso un agente a esta conversación.
  def followed_up?(conversation)
    AiFollowUp.live_for?(conversation.id) || ContactTracking.exists?(conversation_id: conversation.id, status: Motor2::InboxRouter::LIVE)
  end

  def blocker(inbox)
    agent = Motor2::InboxRouter.principal(inbox.account_id, inbox.id)
    return { kind: 'agent', name: agent.name } if agent
    return { kind: 'bot', name: inbox.agent_bot&.name } if inbox.active_bot?

    erp = ErpCollectionBot.active.find_by(account_id: inbox.account_id, mode_b_enabled: true, inbox_id: [inbox.id, nil])
    { kind: 'erp', name: erp.name } if erp
  end
end
