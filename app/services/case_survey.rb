# frozen_string_literal: true

# Plan-Organizador-Sectores F1.5 — Calificar al cerrar (C-ENCUESTA-CASO, capacidad :case_survey). Al resolverse o
# cerrarse un caso de servicio (Soporte u Orden de trabajo; las de taller al entregarse), le pide al cliente que
# califique con la liga de su portal (/servicio/:report_token, la misma calificación 1–5 + comentario de siempre).
#   · el tipo de caso lo puede apagar («Pedir calificación al cerrar», field_settings['ask_rating'], por omisión sí);
#   · una vez por caso (survey_requested_at) y nunca si ya calificó;
#   · sale por la conversación del caso o la más reciente del cliente (CustomerNotice); si no se pudo, queda una nota;
#   · una sola encuesta: en esa conversación no sale el CSAT de Chatwoot en las siguientes 24 h (.recent_for?).
#
#   CaseSurvey.new(ticket).call → :sent | :pending | :no_conversation | :skipped
class CaseSurvey
  STATUSES = %w[resolved closed].freeze
  WINDOW = 24.hours

  # Ya se pidió la del caso en esta conversación: el CSAT de Chatwoot no sale (MessageTemplates::HookExecutionService).
  def self.recent_for?(conversation)
    CaseTicket.where(account_id: conversation.account_id, survey_requested_at: WINDOW.ago..)
              .exists?(["case_tickets.metadata ->> 'survey_conversation_id' = ?", conversation.id.to_s])
  end

  def initialize(ticket)
    @ticket = ticket
  end

  def eligible?
    @ticket.notify_contact.present? && @ticket.account.capability?(:case_survey) && service? && status_ok? &&
      @ticket.csat_rating.nil? && @ticket.survey_requested_at.nil? && asks_rating?
  end

  def call
    return :skipped unless eligible?

    notice = CustomerNotice.new(@ticket.account, @ticket.notify_contact, conversation: @ticket.conversation)
    result = notice.deliver(message)
    result == :sent ? requested!(notice.used_conversation) : note!(result)
    result
  end

  private

  # El tipo de caso la pide y no es de tu propia empresa («Uso interno»: no se le pide calificar).
  # Plan-Encuestas: si una encuesta del módulo ya se manda al cerrar este caso, esta no (no le llegan dos).
  def asks_rating? = type_asks? && @ticket.account.internal_org_ids.exclude?(@ticket.organization_id) && !Surveys::Triggers.covers?(@ticket)

  # Soporte (o sin tipo) y Orden de trabajo; comercial y proyecto no.
  def service?
    klass = @ticket.case_type&.case_class || 'support'
    %w[support work_order].include?(klass)
  end

  # El taller pide al entregar el equipo (cerrado); lo demás al resolverse o cerrarse.
  def status_ok?
    @ticket.workshop? ? @ticket.status == 'closed' : STATUSES.include?(@ticket.status)
  end

  def type_asks?
    @ticket.case_type.nil? || @ticket.case_type.field_setting(:ask_rating)
  end

  def message
    I18n.with_locale(@ticket.account.locale.presence || I18n.default_locale) do
      I18n.t('case_survey.message', name: @ticket.contact.name.to_s.split.first.presence || '', folio: @ticket.folio,
                                    title: @ticket.title, url: Field::Messages.portal_url(@ticket))
    end
  end

  def requested!(conversation)
    meta = @ticket.metadata.to_h.merge('survey_conversation_id' => conversation&.id).compact
    @ticket.update_columns(survey_requested_at: Time.current, metadata: meta) # rubocop:disable Rails/SkipsModelValidations
  end

  def note!(result)
    text = I18n.t("case_survey.not_sent.#{result}", url: Field::Messages.portal_url(@ticket))
    @ticket.case_events.create!(account: @ticket.account, event_type: :internal_note, origin: :system,
                                payload: { field: 'case_survey', content: text })
  end
end
