# frozen_string_literal: true

# Plan-Encuestas — cuando pasa algo en Kontrolya, manda las encuestas que tienen ese disparador (SurveyTrigger), con lo
# que toca: de dónde salió, el caso, a quién califica y la espera. Solo con el módulo Encuestas prendido.
#
#   Surveys::Triggers.fire(:case_closed, ticket)        resuelto o cerrado (el del taller al entregar)
#   Surveys::Triggers.fire(:case_stage, ticket)         llegó a una etapa (conditions column_id)
#   Surveys::Triggers.fire(:visit_done, task_report)    se reportó una visita agendada
#   Surveys::Triggers.fire(:event_attended, attendee)   al cerrar el evento, a quien asistió
#   Surveys::Triggers.fire(:contract_renewal, contract) N días antes de que venza (Surveys::DailyJob)
#   Surveys::Triggers.fire(:conversation_resolved, conversation)
module Surveys::Triggers
  module_function

  def fire(event, record)
    context = context_for(event, record)
    return [] unless context

    triggers(record.account, event).select { |t| matches?(t, context) }.map { |trigger| invite(trigger, record, context) }
  rescue StandardError => e
    Rails.logger.error("[Surveys::Triggers] #{event} #{record.class.name} #{record.id}: #{e.message}")
    []
  end

  # Lo que toca de ese registro (cliente, caso, a quién califica…); nil sin el módulo o sin cliente.
  def context_for(event, record)
    return unless record.account&.capability?(:surveys)

    context = context(event.to_s, record)
    context if context&.dig(:contact)
  end

  def invite(trigger, record, context)
    Surveys::Inviter.new(trigger.survey, context[:contact], source: record, case_ticket: context[:case_ticket],
                                                            evaluated_user: context[:evaluated_user],
                                                            delay: trigger.delay_minutes.minutes, trigger: trigger).call
  end

  # ¿Hay una encuesta del módulo que ya se manda al cerrar este caso? Entonces la calificación de siempre no sale.
  def covers?(ticket)
    return false unless ticket.account.capability?(:surveys)

    context = context('case_closed', ticket)
    triggers(ticket.account, :case_closed).any? { |t| matches?(t, context) }
  end

  def triggers(account, event)
    SurveyTrigger.active.includes(:survey).where(account_id: account.id, event: event.to_s).select { |t| t.survey&.active? }
  end

  def matches?(trigger, context)
    conditions = trigger.conditions.to_h
    conditions.all? { |key, value| value.blank? || context[key.to_sym].nil? || context[key.to_sym] == value }
  end

  def context(event, record)
    case event
    when 'case_closed', 'case_stage' then ticket_context(record)
    when 'visit_done' then { contact: record.contact, case_ticket: record.case_ticket, evaluated_user: record.user }
    when 'event_attended' then { contact: record.contact }
    when 'contract_renewal' then { contact: record.notify_contact, evaluated_user: record.try(:assignee) }
    when 'conversation_resolved' then conversation_context(record)
    when 'appointment_held' then { contact: record.contact, evaluated_user: record.organizer, appointment_type_id: record.appointment_type_id }
    end
  end

  def ticket_context(ticket)
    { contact: ticket.notify_contact, case_ticket: ticket, case_type_id: ticket.case_type_id, column_id: ticket.case_type_column_id,
      evaluated_user: ticket.assignee }
  end

  def conversation_context(conversation)
    { contact: conversation.contact, inbox_id: conversation.inbox_id, evaluated_user: conversation.assignee }
  end
end
