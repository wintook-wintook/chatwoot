# frozen_string_literal: true

# Plan-Encuestas — una encuesta del catálogo (Catálogos › Encuestas). Sus preguntas en Surveys::Questions; cuándo se
# manda en SurveyTrigger; las respuestas de todo Kontrolya en SurveyResponse.
#
#   settings  intro, thanks                          lo que dice al abrir y al terminar
#             low: { case_type_id, assignee, user_id, hours, notify }   calificación baja → caso de recuperación
#                  assignee: evaluated (a quien califican) · owner (responsable del cliente) · user (persona fija)
#             promoter: { review_url, referral }     9–10: pedir reseña (liga de Google) y un referido
#             every_days                             no mandarla al mismo cliente antes de N días (p. ej. NPS cada 90)
#   public_token  la liga general y su QR (/opinion/e/:public_token): mostrador, expo, ticket impreso
class Survey < ApplicationRecord
  belongs_to :account
  belongs_to :created_by, class_name: 'User', optional: true
  has_many :survey_triggers, dependent: :destroy
  has_many :survey_invitations, dependent: :destroy
  has_many :survey_responses, dependent: :nullify

  validates :name, presence: true, length: { maximum: 120 }
  validate :questions_present

  before_validation :normalize
  before_create { self.public_token ||= SecureRandom.base58(16) }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:name) }

  def setting(*path) = settings.to_h.dig(*path.map(&:to_s))

  def question(key) = questions.find { |q| q['key'] == key.to_s }

  # La primera de cada medida: es la que da el NPS, la satisfacción o el esfuerzo de la respuesta.
  def metric_question(type) = questions.find { |q| q['type'] == type }

  def public_path = "/opinion/e/#{public_token}"

  private

  def normalize
    self.name = name.to_s.squish
    self.questions = Surveys::Questions.normalize(questions)
    self.settings = Surveys::Settings.normalize(settings)
  end

  def questions_present
    errors.add(:questions, I18n.t('surveys.errors.no_questions')) if questions.blank?
  end
end
