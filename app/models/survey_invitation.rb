# frozen_string_literal: true

# Plan-Encuestas — una encuesta mandada (o por mandar) a un cliente, con su liga (/opinion/:token). Guarda de dónde
# salió (caso, visita, evento, contrato, conversación, a mano) y a quién del equipo califica.
#
#   status  scheduled (espera su hora: send_at) · sent · pending (no se pudo mandar sola: se manda a mano con la liga)
#           · answered · skipped (no tocaba: ya contestó hace poco, caso abierto…) · expired
class SurveyInvitation < ApplicationRecord
  TTL = 30.days

  belongs_to :account
  belongs_to :survey
  belongs_to :survey_trigger, optional: true
  belongs_to :contact, optional: true
  belongs_to :evaluated_user, class_name: 'User', optional: true
  belongs_to :case_ticket, optional: true
  belongs_to :source, polymorphic: true, optional: true
  has_one :survey_response, dependent: :nullify

  enum status: { scheduled: 0, sent: 1, pending: 2, answered: 3, skipped: 4, expired: 5 }

  before_create do
    self.token ||= SecureRandom.base58(20)
    self.expires_at ||= TTL.from_now
  end

  def path = "/opinion/#{token}"

  def url = "#{ENV.fetch('FRONTEND_URL', '')}#{path}"

  def open? = !answered? && !expired? && (expires_at.nil? || expires_at.future?)
end
