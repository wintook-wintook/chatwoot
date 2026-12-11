# frozen_string_literal: true

# Plan-Encuestas — que el cliente no se harte: reglas de toda la cuenta (Encuestas › Ajustes) y de cada encuesta.
#   · máximo `max` encuestas por cliente en `days` días (de fábrica 2 en 30);
#   · la misma encuesta no antes de su `every_days` (p. ej. el NPS cada 90);
#   · una sola por origen (el mismo caso o visita no la pide dos veces, aunque se reabra);
#   · no a quien tiene un caso abierto (`skip_open_cases`, de fábrica sí) — salvo la que sale de ese mismo caso.
#
#   Surveys::Throttle.new(account).reason(survey, contact, source) → nil (sí se manda) o por qué no
class Surveys::Throttle
  KEY = 'surveys'
  DEFAULTS = { 'max' => 2, 'days' => 30, 'skip_open_cases' => true }.freeze

  def self.settings(account) = DEFAULTS.merge(account.custom_attributes.to_h[KEY].to_h.slice(*DEFAULTS.keys))

  def self.save!(account, raw)
    clean = { 'max' => raw['max'].to_i.clamp(1, 20), 'days' => raw['days'].to_i.clamp(1, 365),
              'skip_open_cases' => ActiveModel::Type::Boolean.new.cast(raw['skip_open_cases']) || false }
    account.update!(custom_attributes: account.custom_attributes.to_h.merge(KEY => clean))
    clean
  end

  def initialize(account)
    @account = account
    @rules = self.class.settings(account)
  end

  def reason(survey, contact, source = nil)
    return 'no_contact' unless contact
    return 'same_source' if same_source?(survey, source)
    return 'too_many' if too_many?(contact)
    return 'too_soon' if survey.setting(:every_days) && answered_recently?(survey, contact)

    'open_case' if open_case?(contact, source)
  end

  private

  def same_source?(survey, source) = source && sent.exists?(survey_id: survey.id, source_type: source.class.name, source_id: source.id)

  def too_many?(contact) = sent.where(contact_id: contact.id, sent_at: @rules['days'].days.ago..).count >= @rules['max']

  def sent = SurveyInvitation.where(account_id: @account.id).where.not(status: %i[skipped expired])

  def answered_recently?(survey, contact)
    SurveyResponse.where(survey_id: survey.id, contact_id: contact.id)
                  .exists?(answered_at: survey.setting(:every_days).days.ago..)
  end

  def open_case?(contact, source)
    return false unless @rules['skip_open_cases']

    scope = CaseTicket.where(account_id: @account.id, contact_id: contact.id).where.not(status: %w[resolved closed cancelled])
    scope = scope.where.not(id: source.id) if source.is_a?(CaseTicket)
    scope.exists?
  end
end
