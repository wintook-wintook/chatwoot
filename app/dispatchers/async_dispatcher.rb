class AsyncDispatcher < BaseDispatcher
  def dispatch(event_name, timestamp, data)
    EventDispatcherJob.perform_later(event_name, timestamp, data)
  end

  def publish_event(event_name, timestamp, data)
    event_object = Events::Base.new(event_name, timestamp, data)
    # feat/chat_interno (plan v2): en «Interno» solo avisos (ver InternalChannel::Events).
    if InternalChannel::Events.internal?(data)
      return InternalChannel::Events.publish_internal(listeners, InternalChannel::Events::ASYNC_LISTENERS,
                                                      event_object.method_name, event_object)
    end
    # Probador de agentes: una plática de prueba no sale a ninguna parte (ver AgentTester::Events).
    if AgentTester::Events.tester?(data)
      return InternalChannel::Events.publish_internal(listeners, AgentTester::Events::ASYNC_LISTENERS,
                                                      event_object.method_name, event_object)
    end

    publish(event_object.method_name, event_object)
  end

  def listeners
    [
      AutomationRuleListener.instance,
      CampaignListener.instance,
      CaseTicketListener.instance, # @tickets_cases — reapertura por respuesta del cliente
      CommandAgentListener.instance, # proyecto@commands_agents
      CsatSurveyListener.instance,
      EventCaptureListener.instance, # Eventos — captar en la expo con etiqueta NFC
      HookListener.instance,
      InstallationWebhookListener.instance,
      KanbanFunnelListener.instance, # Embudo de contactos — la conversación mueve su tarjeta
      NotificationListener.instance,
      ParticipationListener.instance,
      ReportingEventListener.instance,
      ServiceConfirmationListener.instance, # proyecto@hoja_buscar — etiqueta «pago_confirmado»
      SurveyListener.instance, # Plan-Encuestas — encuestas al resolver la conversación
      WebhookListener.instance
    ]
  end
end
