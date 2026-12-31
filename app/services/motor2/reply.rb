# frozen_string_literal: true

# Motor 2.0 — el cliente escribió y su conversación la atiende un agente 2.0. Lo de siempre
# (baja, vendedor atendiendo, calificación de campaña, palabras clave, bienvenida) se hace con
# las mismas piezas del 1.0, sin tocarlas; la respuesta la escribe Motor2::Runner.
#
# Un turno a la vez por seguimiento (with_lock: también lo usa ContactTrackingJob, así que un
# intento y una respuesta nunca salen juntos).
class Motor2::Reply
  def initialize(tracking, message)
    @tracking = tracking
    @message = message
    @conversation = message.conversation
    @config = Motor2::Config.for(tracking)
  end

  def call
    # Campaña: la respuesta automática de su WhatsApp Business no cuenta como que contestó (los toques siguen y la
    # IA no le contesta a la máquina).
    return if Motor2::AutoReply.new(@tracking, @message).call

    ProspectLists.promote!(@conversation.contact) # contestó: deja la cuarentena de la lista fría (aunque sea para darse de baja)
    return opt_out! if opt_out_requested?
    return if TrackingCampaigns::HandoffAttention.seller_owns?(@conversation, since: @tracking.created_at)

    Motor2::AfterGoal.during(@tracking) { attend } # ya lo había logrado: se le contesta igual
  end

  private

  def attend
    Motor2::FollowUp.revive!(@tracking) # contestó después del último recordatorio
    note_replied_touch!
    # Con seguimiento corto (Motor2::FollowUp), ese manda y los toques que faltaban ya no salen; si no, queda un solo
    # toque de recuperación en 3 días hábiles (ProspectReply).
    if TrackingCampaigns::CommunicateRepeats.applies?(@tracking.tracking_campaign)
      # Comunicar: las repeticiones siguen programadas; al tocar cada una, SendGate decide si todavía le llega.
    elsif Motor2::FollowUp.plan_for(@config.function)
      stop_campaign_touches!
    else
      ContactTrackings::ProspectReply.call(@tracking, at: @message.created_at)
    end
    TrackingCampaigns::ProspectClassifier.call(@tracking, @message)
    @tracking.with_lock { turn }
  end

  def text = @message.content.to_s

  # Campaña con Vendedor IA: después de qué toque contestó la primera vez (resultados «por toque»).
  def note_replied_touch!
    state = @tracking.motor2_state.to_h
    return unless @tracking.tracking_campaign&.motor2? && state['touches_sent'] && !state.key?('replied_on_touch')

    @tracking.update_columns(motor2_state: state.merge('replied_on_touch' => state['touches_sent'])) # rubocop:disable Rails/SkipsModelValidations
  end

  # Campaña con Vendedor IA: contestó, así que los toques que faltaban ya no salen solos (pase lo que pase con la
  # respuesta del vendedor: antes seguían si su respuesta no preguntaba nada). Si deja de contestar, lo retoma el
  # seguimiento corto del vendedor (Motor2::FollowUp).
  def stop_campaign_touches!
    return unless @tracking.tracking_campaign&.motor2? && %w[pending scheduled].include?(@tracking.status)

    @tracking.update_columns(status: 'active', scheduled_for: Motor2::InboxRouter::NO_ATTEMPTS.from_now, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Campaña con IA con etiqueta «no…» (TrackingCampaigns::CampaignKit): solo la baja dicha así es general; «no me
  # inviten» lo decide su agente (no_contactar → sale de las campañas de ese tipo, no de todo).
  def opt_out_requested?
    campaign = @tracking.tracking_campaign
    if campaign&.motor2? && TrackingCampaigns::CampaignKit.label(campaign.brief, 'opt_out').present?
      return ContactTrackings::OptOut.hard_requested_in?(text)
    end

    ContactTrackings::OptOut.requested_in?(text)
  end

  # Baja de todo: el contacto queda dado de baja con la etiqueta «baja» (también la conversación) y, en una campaña,
  # se le contesta (la respuesta «Pide la baja de todo» de la campaña o la de fábrica).
  def opt_out!
    return unless ContactTrackings::OptOut.call(@conversation.contact, source: 'reply')

    @conversation.add_labels([ContactTrackings::OptOut::LABEL])
    campaign = @tracking.tracking_campaign
    return unless campaign&.motor2?

    reply = TrackingCampaigns::CampaignKit.reply(campaign.brief, 'unsubscribe')
    Motor2::Delivery.send_reply(@tracking, @conversation, reply) if reply.present?
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    Rails.logger.warn("[Motor2::Reply] baja #{@tracking.id}: #{e.class}: #{e.message}")
  end

  # Sin `return` dentro del bloque de with_lock: en Rails 7 salir así deshace la transacción.
  def turn
    if Motor2::LIVE.exclude?(@tracking.status)
      nil
    elsif human_stepped_in?
      @tracking.pause!
    else
      Motor2::TicketHook.call(@message)
      # Mismo orden que el 1.0: bienvenida, palabras clave y luego la respuesta. Los agentes de una
      # función (Atención a prospectos…) la mandan combinada con su primera respuesta, en un mensaje.
      combined = combined_welcome
      greeted_only = combined.nil? && welcome! && ContactTrackings::WelcomeMessage.only_greeting?(text)
      answer(welcome: combined) unless greeted_only || keyword_fired?
    end
  end

  # Una persona le escribió al cliente después del último mensaje del agente: se hace a un lado.
  def human_stepped_in?
    since = @conversation.messages.where("#{AiFollowUp.message_attr_sql('ai_agent')} = 'true'").maximum(:created_at) ||
            @tracking.created_at
    @conversation.messages.where(message_type: :outgoing, private: false, sender_type: 'User')
                 .where('created_at > ?', since)
                 .where("COALESCE(#{AiFollowUp.message_attr_sql('ai_agent')}, '') <> 'true'").exists?
  end

  def keyword_fired?
    text.present? && ContactTrackings::KeywordActionService.new(@tracking, text, 'incoming').call
  end

  # La bienvenida de la ficha, una sola vez por seguimiento. Si el mensaje trae pregunta, se
  # contesta también (lección f52f3c79: la bienvenida se comía la pregunta).
  def welcome!
    return false if @config.welcome.blank? || state['welcome_sent']

    Motor2::Delivery.send_reply(@tracking, @conversation, welcome_text)
    names = Motor2::Skills::Files.welcome_names(@tracking.tracking_template)
    ContactTrackings::EventFiles.deliver(@tracking.tracking_template, @conversation, names, Motor2::Delivery.sender(@config.account))
    state.files_sent.concat(@tracking.tracking_template.ai_agent_attachments.where(name: names).ids)
    state['welcome_sent'] = true
    save_state
    true
  end

  # La bienvenida que va al inicio de la primera respuesta (agentes de una función), o nil.
  def combined_welcome
    return nil unless @config.function && @config.welcome.present? && !state['welcome_sent']

    welcome_text
  end

  # Con {{contacto}} y {{agente}} llenos (Motor2::Welcome, 2026-12-10).
  def welcome_text
    Motor2::Welcome.render(@config.welcome, contact: @tracking.contact, agent_name: @config.display_name)
  end

  def answer(welcome: nil)
    booked_before = booked_count
    case_before = state['case_folio']
    result = Motor2::Runner.new(@config, state: state, conversation: @conversation, tracking: @tracking, welcome: welcome).call
    return failed(result.error) if result.error

    state['welcome_sent'] = true if welcome
    deliver(result, booked: booked_count > booked_before, case_created: state['case_folio'].present? && state['case_folio'] != case_before)
  end

  def deliver(result, booked: false, case_created: false)
    kind = closing_kind(result.decision, booked, case_created)
    # Con mensaje final de la empresa, primero lo que hace (asignar, oportunidad) para que lleve a quién y el folio.
    early = kind && result.decision && kind != 'discarded'
    if early
      save_state # lo de este turno (respuestas, temperatura) para la nota y el registro del prospecto
      apply_decision(result)
    end
    send_with_files(result, with_closing(result.reply, kind, booked))
    result.after.each(&:call)
    Motor2::Labels.apply(@conversation, result.labels)
    apply_decision(result) unless early
    follow_up(result)
  end

  # Si deja de contestar. Con un asesor ya avisado (state['passed']) no se le busca: le toca al asesor.
  def follow_up(result)
    return Motor2::FollowUp.cancel!(@tracking) if state['passed'] && Motor2::LIVE.include?(@tracking.reload.status)

    Motor2::FollowUp.schedule!(@tracking, @config.function, result.reply) unless result.decision
    Motor2::ContactPassJob.set(wait: Motor2::ContactPassJob::WAIT).perform_later(@tracking.id, @message.id) if state['pass_pending']
  end

  def send_with_files(result, text)
    Motor2::Delivery.send_reply(@tracking, @conversation, text, trace: result.trace, attachments: result.attachments.pluck(:signed_id),
                                                                exact: result.exact == true)
    state.files_sent.concat(result.attachments.pluck(:id)).uniq!
    save_state
  end

  def apply_decision(result)
    Motor2::Outcomes.new(@tracking, @conversation, @config).apply(*result.decision) if result.decision
  end

  # --- mensaje final de la empresa (Motor2::Functions::ProspectClosing, 2026-12-10) ---------------------------------
  def closing_kind(decision, booked, case_created)
    decision = Motor2::Functions::CampaignTalk.closing_decision(@config.function, decision, @tracking)
    Motor2::Functions::ProspectClosing.kind_for(@config.function, decision, booked: booked, sent: state['closing_sent'].present?,
                                                                            case_created: case_created)
  end

  def with_closing(reply, kind, booked)
    return reply unless kind

    closing = Motor2::Functions::ProspectClosing.new(@config.function, kind, conversation: @conversation, state: state.to_h,
                                                                             booked: booked, outcome: @tracking.reload.outcome).text
    state['closing_sent'] = true if kind == 'qualified' && closing
    Motor2::Functions::ProspectClosing.join(reply, closing, kind)
  end

  # Las citas que siguen en pie en la memoria (para saber si se agendó una en este turno).
  def booked_count = Array(state['appointments']).count { |a| !a.to_h['cancelled'] } + (state['appointment'].present? ? 1 : 0)

  def failed(error)
    Rails.logger.error("[Motor2] seguimiento ##{@tracking.id}: #{error}")
    @tracking.update_columns(last_error: error.to_s.first(250), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def state = @state ||= Motor2::State.new(@tracking.motor2_state)

  # Con mensaje final de la empresa la decisión se aplica antes de guardar: la oportunidad que creó no se pierde.
  def save_state
    kept = @tracking.motor2_state.to_h.slice(TrackingCampaigns::LeadOpportunity::STATE_KEY)
    @tracking.update_columns(motor2_state: state.to_h.merge(kept), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
