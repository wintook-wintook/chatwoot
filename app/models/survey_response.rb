# frozen_string_literal: true

# Plan-Encuestas — una respuesta, venga de donde venga (todo Kontrolya cae aquí).
#
#   channel   whatsapp · email · link (su liga) · qr (liga general) · interview (la llenó el equipo con el cliente)
#             · portal · campaign · agent
#   answers   { 'q1' => { 'text' => '¿Nos recomendarías?', 'type' => 'nps', 'value' => 9 }, … }
#   nps / csat / ces  la primera pregunta de cada medida (csat de 1 a 5)
#   band      promoter · passive · detractor (NPS) o good · neutral · bad (satisfacción); low = alguna respuesta baja
#   legacy_key  'case:12' / 'tracking:34': la calificación de antes (al cerrar un caso) o de una campaña de encuesta,
#             copiada aquí para que salga en los resultados (Surveys::Mirror)
#   recovery_case_id  el caso de recuperación que abrió la calificación baja
class SurveyResponse < ApplicationRecord
  CHANNELS = %w[whatsapp email link qr interview portal campaign agent].freeze

  belongs_to :account
  belongs_to :survey, optional: true
  belongs_to :survey_invitation, optional: true
  belongs_to :contact, optional: true
  belongs_to :organization, optional: true
  belongs_to :case_ticket, optional: true
  belongs_to :evaluated_user, class_name: 'User', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :recovery_case, class_name: 'CaseTicket', optional: true

  validates :channel, inclusion: { in: CHANNELS }

  scope :recent, -> { order(answered_at: :desc) }
  scope :between, ->(range) { where(answered_at: range) }

  def promoter? = band == 'promoter'

  def detractor? = band == 'detractor'

  # El nombre de su encuesta; lo de antes (sin encuesta del catálogo) con el nombre de dónde salió, en el idioma de la cuenta.
  def title
    return survey.name if survey

    I18n.with_locale(account.locale.presence || I18n.default_locale) do
      I18n.t("surveys.legacy.#{legacy_key.to_s.split(':').first}", default: I18n.t('surveys.legacy.other'))
    end
  end
end
