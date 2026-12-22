# Agente de soporte · F18 (docs/agente_soporte_plan.md §10.1), reglas de encuestas: «no se mandó la encuesta».
# Hay tres y no se encima una con otra:
#   - de la conversación (CSAT): al resolverla, si la bandeja la tiene (MessageTemplates::HookExecutionService);
#   - del caso al cerrarlo (CaseSurvey): Soporte u Orden de trabajo, si el tipo la pide y el cliente no ha calificado;
#   - del módulo Encuestas (Surveys::Triggers): con su disparador; si una cubre el cierre del caso, la del caso no sale.
#   Support::Checks::Rules::Surveys.new(account:, user:, grant:, zone:).call(conversation: 123) | .call(ticket: 'SOP-0042')
class Support::Checks::Rules::Surveys
  MODULE_STATUS = { 'scheduled' => 'espera su hora', 'sent' => 'se mandó', 'pending' => 'no se pudo mandar sola (mándala a mano con su liga)',
                    'answered' => 'ya la contestó', 'skipped' => 'no tocaba (ya había contestado hace poco)', 'expired' => 'venció' }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(conversation: nil, ticket: nil)
    if ticket.present?
      @ticket = Support::Checks::Rules::Tickets.new(account: @account, user: @user, grant: @grant).send(:find_ticket, ticket)
      return report("La encuesta del caso #{@ticket.folio}", case_findings + module_findings(case_ticket_id: @ticket.id))
    end

    @conversation = @account.conversations.find_by(display_id: conversation.to_s[/\d+/]) ||
                    raise(ArgumentError, 'Dime el número de la conversación (#N) o el folio del caso.')
    report("La encuesta de la conversación ##{@conversation.display_id}",
           csat_findings + module_findings(source_type: 'Conversation', source_id: @conversation.id))
  end

  private

  def report(target, findings) = Support::Report.new(check: 'module_rules', target: target, findings: findings)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  # ---- de la conversación (CSAT) ----
  def csat_findings
    sent = @conversation.messages.find_by(content_type: :input_csat)
    return [csat_sent(sent)] if sent

    [csat_blocker || finding('rules.surveys.csat_due', 'unknown', 'Le tocaba la encuesta y no hay registro de que saliera',
                             detail: 'Sale cuando llega un mensaje después de resolverla; si se resolvió y nadie volvió a escribir, sale entonces.')]
  end

  def csat_sent(message)
    answered = CsatSurveyResponse.exists?(message_id: message.id)
    status = message.failed? ? 'fail' : 'ok'
    title = message.failed? ? "La encuesta no salió (#{at(message.created_at)})" : "La encuesta se mandó el #{at(message.created_at)}"
    finding('rules.surveys.csat_sent', status, title, detail: answered ? 'Ya la contestó.' : 'Todavía no la contesta.')
  end

  def csat_blocker
    inbox = @conversation.inbox
    if !@conversation.resolved?
      finding('rules.surveys.csat_not_resolved', 'ok', 'Todavía no está resuelta: la encuesta sale al resolverla')
    elsif !inbox.csat_survey_enabled?
      finding('rules.surveys.csat_off', 'warn', "La bandeja «#{inbox.name}» no tiene la encuesta de satisfacción (CSAT)",
              where: "Ajustes › Bandejas › «#{inbox.name}» › Configuración", action: 'Actívala con «Activar encuesta de satisfacción (CSAT)».',
              fix: { key: 'enable_csat', params: { inbox_id: inbox.id } })
    elsif @conversation.campaign.present?
      finding('rules.surveys.csat_campaign', 'ok', 'Es de una campaña: a esas no se les manda encuesta')
    elsif CaseSurvey.recent_for?(@conversation)
      finding('rules.surveys.csat_case', 'ok', 'Se mandó la del caso en su lugar (para no mandarle dos)')
    end
  end

  # ---- del caso ----
  def case_findings
    return [finding('rules.surveys.case_rated', 'ok', 'El cliente ya calificó este caso')] if @ticket.csat_rating
    if @ticket.survey_requested_at
      return [finding('rules.surveys.case_requested', 'ok', "Se le pidió calificar el #{at(@ticket.survey_requested_at)}")]
    end

    [case_blocker || not_sent_note || finding('rules.surveys.case_due', 'unknown', 'Le toca, pero no hay registro de que se pidiera')]
  end

  def case_blocker
    survey = CaseSurvey.new(@ticket)
    if !@account.capability?(:case_survey)
      finding('rules.surveys.case_off', 'warn', 'Tu cuenta no pide calificación al cerrar casos')
    elsif !survey.send(:service?)
      finding('rules.surveys.case_class', 'ok', 'Solo se pide en casos de Soporte y Órdenes de trabajo')
    elsif !survey.send(:status_ok?)
      finding('rules.surveys.case_open', 'ok', 'Se pide al resolverlo o cerrarlo (el del taller, al entregar)')
    else
      type_blocker(survey)
    end
  end

  def type_blocker(survey)
    if !survey.send(:type_asks?)
      finding('rules.surveys.case_type_off', 'warn', "El tipo «#{@ticket.case_type&.name}» tiene apagado «Pedir calificación al cliente al cerrar»",
              where: 'Tickets › Tipos de caso')
    elsif @account.internal_org_ids.include?(@ticket.organization_id)
      finding('rules.surveys.case_internal', 'ok', 'Es de tu propia empresa (uso interno): no se le pide calificar')
    elsif Surveys::Triggers.covers?(@ticket)
      finding('rules.surveys.case_module', 'ok', 'La manda una encuesta del módulo Encuestas en su lugar')
    elsif @ticket.notify_contact.nil?
      finding('rules.surveys.case_no_contact', 'warn', 'El caso no tiene un cliente a quién pedírsela')
    end
  end

  def not_sent_note
    note = @ticket.case_events.where(event_type: :internal_note).order(created_at: :desc).find do |event|
      event.payload.to_h['field'] == 'case_survey'
    end
    return unless note

    finding('rules.surveys.case_not_sent', 'fail', 'No se pudo mandar', detail: note.payload['content'].to_s.truncate(300))
  end

  # ---- módulo Encuestas ----
  def module_findings(**where)
    SurveyInvitation.where(account_id: @account.id, **where).includes(:survey).order(created_at: :desc).limit(3).map do |invitation|
      status = invitation.pending? ? 'warn' : 'ok'
      finding('rules.surveys.module', status, "Encuesta «#{invitation.survey&.name}»: #{MODULE_STATUS.fetch(invitation.status, invitation.status)}",
              detail: invitation.pending? ? "Su liga: #{invitation.url}" : nil)
    end
  end

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
