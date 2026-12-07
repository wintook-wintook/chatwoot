# frozen_string_literal: true

# Plan-Encuestas — la configuración de una encuesta (Survey#settings), limpia. Ver Survey.
module Surveys::Settings
  ASSIGNEES = %w[evaluated owner user].freeze

  module_function

  def normalize(raw)
    raw = raw.to_h.deep_stringify_keys
    { 'intro' => text(raw['intro'], 500), 'thanks' => text(raw['thanks'], 500), 'low' => low(raw['low']),
      'promoter' => promoter(raw['promoter']), 'every_days' => raw['every_days'].presence&.to_i&.clamp(1, 365) }.compact
  end

  def text(value, max) = value.to_s.strip.first(max).presence

  # Calificación baja → caso de recuperación (sin case_type_id no se abre caso: solo se avisa).
  def low(raw)
    raw = raw.to_h
    { 'case_type_id' => raw['case_type_id'].presence&.to_i, 'assignee' => raw['assignee'].to_s.presence_in(ASSIGNEES) || 'evaluated',
      'user_id' => raw['user_id'].presence&.to_i, 'hours' => (raw['hours'].presence || 48).to_i.clamp(1, 720),
      'notify' => raw.fetch('notify', true) != false && raw['notify'].to_s != 'false' }.compact
  end

  def promoter(raw)
    raw = raw.to_h
    url = raw['review_url'].to_s.strip
    { 'review_url' => (url if url.match?(%r{\Ahttps?://\S+\z})), 'referral' => raw['referral'].to_s == 'true' || raw['referral'] == true }.compact
  end
end
