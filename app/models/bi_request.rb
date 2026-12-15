# frozen_string_literal: true

# Tablero de control — «Lo que pediste y no hay» (Plan-Informes-BI, los cuatro caminos). Nunca se queda en «no hay el
# dato»: cada pregunta sin métrica queda aquí con su caso, para resolverla y para saber qué construir.
#
#   case_kind  B (los datos existen, falta la métrica) · C (vive en el sistema administrativo y no lo traemos) ·
#              D (nadie lo captura)
#   status     new · attended · dismissed
class BiRequest < ApplicationRecord
  CASES = %w[B C D].freeze
  STATUSES = %w[new attended dismissed].freeze
  SOURCES = %w[dali constructor board].freeze

  belongs_to :account
  belongs_to :user, optional: true

  validates :question, presence: true, length: { maximum: 1000 }
  validates :case_kind, inclusion: { in: CASES }
  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: SOURCES }

  scope :open_requests, -> { where(status: 'new') }

  # La misma pregunta (por sus raíces) en los últimos 30 días no se anota dos veces.
  #   details: case_kind, missing, source
  def self.note!(account:, user:, question:, **details)
    recent = account.bi_requests.where(created_at: 30.days.ago..).to_a
    same = recent.find { |r| CrmBuilder::Requests.same?(r.question, question) }
    return same if same

    kind = details[:case_kind].to_s
    account.bi_requests.create!(user: user, question: question.to_s.squish.first(1000), source: details[:source],
                                case_kind: CASES.include?(kind) ? kind : 'B', missing: details[:missing].to_s.first(500))
  end
end
