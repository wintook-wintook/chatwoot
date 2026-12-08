# frozen_string_literal: true

# Plan-Encuestas — lo que ya se contestaba antes del módulo también cae en el registro de respuestas, sin cambiar cómo
# funciona (una sola vez por origen: legacy_key):
#   · la calificación al cerrar un caso (portal del servicio, 1 a 5 + comentario) → 'case:ID'
#   · la encuesta de una campaña con IA (WhatsApp o correo) → 'tracking:ID'
module Surveys::Mirror
  CAMPAIGN_TYPES = { 'scale10' => 'nps', 'scale5' => 'rating', 'yesno' => 'yesno', 'open' => 'open' }.freeze
  SCORED = %w[nps rating].freeze

  module_function

  def case_rating(ticket)
    return unless ticket.csat_rating

    answers = { 'rating' => { 'text' => I18n.t('surveys.legacy.case_question'), 'type' => 'rating', 'value' => ticket.csat_rating } }
    answers['why'] = { 'text' => I18n.t('surveys.legacy.comment'), 'type' => 'open', 'value' => ticket.csat_comment } if ticket.csat_comment.present?
    save("case:#{ticket.id}", ticket.account, answers, channel: 'portal', contact: ticket.contact, case_ticket: ticket,
                                                       evaluated_user: ticket.assignee,
                                                       organization_id: ticket.organization_id, source: ticket, answered_at: ticket.csat_at)
  end

  def campaign(tracking)
    answers = campaign_answers(tracking)
    return if answers.empty?

    survey = Survey.find_by(account_id: tracking.account_id, id: tracking.tracking_campaign&.brief.to_h['survey_id'])
    save("tracking:#{tracking.id}", tracking.account, answers, channel: 'campaign', contact: tracking.contact, source: tracking,
                                                               organization_id: tracking.contact&.organization_id, survey: survey)
  end

  def campaign_answers(tracking)
    items = Array(tracking.tracking_campaign&.brief.to_h['survey_items'])
    tracking.motor2_state.to_h['survey'].to_h.each_with_object({}) do |(number, answer), out|
      item = items[number.to_i - 1].to_h
      type = CAMPAIGN_TYPES.fetch(item['type'].to_s, 'open')
      value = SCORED.include?(type) ? answer['calificacion'] : answer['respuesta']
      out["q#{number}"] = { 'text' => item['text'].to_s, 'type' => type, 'value' => value } if value.present?
    end
  end

  def save(key, account, answers, channel:, contact:, organization_id:, source:, case_ticket: nil, evaluated_user: nil, answered_at: nil, # rubocop:disable Metrics/ParameterLists
           survey: nil)
    return if SurveyResponse.exists?(legacy_key: key)

    SurveyResponse.create!(account: account, survey: survey, legacy_key: key, channel: channel, answers: answers, contact: contact,
                           organization_id: organization_id, case_ticket: case_ticket, evaluated_user: evaluated_user, source: source,
                           answered_at: answered_at || Time.current, **legacy_metrics(answers))
  rescue StandardError => e
    Rails.logger.warn("[Surveys::Mirror] #{key}: #{e.message}")
    nil
  end

  # Sin encuesta del catálogo: baja = NPS 6 o menos o satisfacción 2 o menos.
  def legacy_metrics(answers)
    nps = Surveys::Metrics.first_value(answers, 'nps')
    csat = Surveys::Metrics.first_value(answers, 'rating')
    { nps: nps, csat: csat, band: Surveys::Metrics.band_of(nps: nps, csat: csat), comment: Surveys::Metrics.comment(answers),
      low: (nps.to_i <= 6 && !nps.nil?) || (csat.to_i <= 2 && !csat.nil?) }
  end
end
