# frozen_string_literal: true

# ================================================================================
# proyecto@automatizacion_campanas — CREAR EL SEGUIMIENTO DE UN INSCRITO
# ================================================================================
# Lo que hacía BulkAssignService por cada contacto, sacado para que lo usen igual el lote
# y la automatización (TrackingCampaigns::Enroll):
#
#   · el canal es SIEMPRE el inbox de la campaña: se reusa una conversación del contacto
#     en ese inbox si la hay. Si no la hay, NO se abre al inscribir (Fase 2, plan §13 paso
#     2.7): ContactTrackingJob la abre con #open_conversation cuando sale el primer mensaje.
#     Así una campaña de 1,000 contactos programada para mañana no deja hoy 1,000
#     conversaciones abiertas y asignadas;
#   · el seguimiento copia la configuración de la plantilla (Agente IA) de la campaña;
#   · se encola ContactTrackingJob para la hora calculada (ExecutePendingJob también lo
#     toma a su hora, como siempre). Con despachador (TrackingDispatch) no se encola nada:
#     TrackingDispatch::DispatchJob lo toma a su hora.
# ================================================================================
class TrackingCampaigns::TrackingBuilder
  DEFAULT_MAX_ATTEMPTS = 3

  # conversation: la que disparó la automatización; se usa si es del inbox de la campaña.
  def initialize(campaign, contact, agent: nil, note: nil, conversation: nil)
    @campaign = campaign
    @account = campaign.account
    @contact = contact
    @conversation = conversation if conversation&.inbox_id == campaign.inbox_id
    @agent = agent || @account.users.first
    @note = note || '📋 Seguimiento asignado de forma masiva'
  end

  # La conversación que va a usar el seguimiento: la del contacto en el inbox de la
  # campaña, la más reciente abierta primero. nil si no tiene.
  def existing_conversation
    @existing_conversation ||= @conversation || @contact.conversations
                                                        .where(inbox_id: @campaign.inbox_id)
                                                        .order(status: :asc, last_activity_at: :desc)
                                                        .first
  end

  # El id del ContactTracking creado, programado para `scheduled_for`.
  def create!(scheduled_for:)
    @scheduled_for = scheduled_for
    tracking_id = insert_tracking(existing_conversation&.id)
    ContactTrackingJob.set(wait_until: @scheduled_for).perform_later(tracking_id) unless TrackingDispatch.enabled_for?(@account.id)
    tracking_id
  end

  # Abre la conversación del contacto en el inbox de la campaña, asignada al agente y con la
  # nota privada. La usa ContactTrackingJob al enviar el primer mensaje. nil si no se pudo.
  # tracking: el seguimiento que la abre (prospeccion P3: anota qué asunto recibió).
  def open_conversation(tracking: nil)
    return nil unless @agent

    @tracking = tracking

    contact_inbox = ContactInboxBuilder.new(contact: @contact, inbox: @campaign.inbox).perform
    # Campaña con Vendedor IA: nace SIN responsable (la atiende la IA; «Agente IA» en la conversación) y con la marca
    # «ai_campaign» para que la asignación automática de la bandeja no se la dé a nadie; al entregarla, se asigna
    # (Motor2::HandoffAssign). El de una lista fría en cuarentena nace además pospuesto (Motor2::ListConversation).
    motor2 = @campaign.motor2?
    quiet = motor2 && @contact.list_quarantine?
    extra = email_subject_attributes.merge(motor2 ? { 'ai_campaign' => @campaign.id } : {})
    conversation = ConversationBuilder.new(
      params: ActionController::Parameters.new({ assignee_id: motor2 ? nil : @agent.id, additional_attributes: extra,
                                                 status: quiet ? 'snoozed' : nil }.compact),
      contact_inbox: contact_inbox
    ).perform
    Messages::MessageBuilder.new(@agent, conversation, { content: @note, private: true }).perform
    conversation
  rescue StandardError => e
    Rails.logger.warn "[TrackingCampaigns::TrackingBuilder] No se pudo abrir conversación: #{e.message}"
    nil
  end

  private

  # prospeccion F1: en correo, el asunto de la campaña (con {{contacto}} / {{empresa}}).
  # Sin asunto, el mailer pone «[#N] Nuevos mensajes en esta conversación».
  # prospeccion P3: con prueba A/B, el asunto A o B que toque, anotado en el seguimiento.
  def email_subject_attributes
    return {} unless @campaign.inbox&.email?

    template, variant = TrackingCampaigns::SubjectTest.pick(@campaign)
    subject = TrackingCampaigns::EmailSubject.render(template, @contact, @campaign)
    return {} unless subject

    @tracking&.update_column(:subject_variant, variant) if variant # rubocop:disable Rails/SkipsModelValidations
    { mail_subject: subject }
  end

  def template
    @template ||= @campaign.tracking_template
  end

  # insert! y no create!, como hacía el lote: ContactTracking valida en el alta que
  # scheduled_for no esté en el pasado, y una inscripción programada para "ahora" ya es
  # pasado cuando se valida. Las otras reglas (un Agente IA activo por inbox, conversación
  # del mismo inbox) ya las resolvieron Enroll y #existing_conversation.
  # rubocop:disable Rails/SkipsModelValidations
  def insert_tracking(conversation_id)
    now = Time.current
    ContactTracking.insert!(tracking_attributes(conversation_id).merge(created_at: now, updated_at: now),
                            returning: [:id]).rows.first.first
  end
  # rubocop:enable Rails/SkipsModelValidations

  # Los intentos los define el Agente IA, igual que en la acción "Asignar Agente IA"
  # (ActionService#assign_tracking_template): uno por plantilla WhatsApp; sin plantillas,
  # DEFAULT_MAX_ATTEMPTS mensajes con IA. Con un número fijo, un agente con menos
  # plantillas que intentos dejaba seguimientos que no pasan la validación y nunca salían.
  # feat/ficha_agente_ia: la misma regla que el agente (plantillas, o los de su ficha, o 3).
  def max_attempts = template.follow_up_attempts

  def tracking_attributes(conversation_id)
    base_attributes(conversation_id).merge(@campaign.motor2? ? campaign_touches : {})
  end

  # Comunicar: el primer mensaje y sus repeticiones en fechas (TrackingCampaigns::CommunicateRepeats).
  def campaign_touches
    touches = TrackingCampaigns::Motor2Brief.tracking_touches(@campaign)
    return touches unless TrackingCampaigns::CommunicateRepeats.applies?(@campaign)
    # En «Prueba real» no se esperan las fechas: salen cada pocos minutos, como los toques de las demás.
    return TrackingCampaigns::CommunicateRepeats.test_touches(touches) if @campaign.test_run?

    touches.merge(TrackingCampaigns::CommunicateRepeats.tracking_attributes(@campaign, @scheduled_for, touches))
  end

  # Campaña con Vendedor IA: los toques (cuántos, cada cuánto, plantilla de cada uno) son de la campaña.
  def base_attributes(conversation_id)
    {
      account_id: @account.id, contact_id: @contact.id, inbox_id: @campaign.inbox_id, conversation_id: conversation_id,
      tracking_template_id: template.id, tracking_campaign_id: @campaign.id, objective: template.objective,
      scheduled_for: @scheduled_for, max_attempts: max_attempts, attempt_count: 0,
      retry_interval_value: template.retry_interval_value || 30, retry_interval_unit: template.retry_interval_unit || 'minutes',
      ai_context: template.ai_context, complementary_prompt: template.complementary_prompt,
      whatsapp_templates: template.whatsapp_templates || [], keyword_actions: template.keyword_actions || [],
      calendar_integration_ids: template.calendar_integration_ids || [],
      calendar_event_duration: template.calendar_event_duration || 30,
      response_adjustments_count: 0, status: 'pending'
    }
  end
end
