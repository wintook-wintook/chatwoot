# == Schema Information
#
# Table name: support_solutions
#
#  id                :bigint           not null, primary key
#  account_ids       :jsonb            not null
#  codes             :jsonb            not null
#  failed_count      :integer          default(0), not null
#  last_suggested_at :datetime
#  reviewed_at       :datetime
#  signature         :string           not null
#  source            :string           default("catalog"), not null
#  status            :string           default("pending"), not null
#  steps             :text             not null
#  title             :string           not null
#  topic             :string           not null
#  worked_count      :integer          default(0), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  reviewed_by_id    :bigint
#
# Indexes
#
#  index_support_solutions_on_codes                 (codes) USING gin
#  index_support_solutions_on_reviewed_by_id        (reviewed_by_id)
#  index_support_solutions_on_signature_and_status  (signature,status)
#
# Foreign Keys
#
#  fk_rails_...  (reviewed_by_id => users.id) ON DELETE => nullify
#
class SupportSolution < ApplicationRecord
  SOURCES = %w[catalog written].freeze
  STATUSES = %w[pending approved review discarded].freeze
  # Se retira sola cuando ya falló al menos esto y más veces de las que funcionó.
  RETIRE_AFTER_FAILS = 2

  belongs_to :reviewed_by, class_name: 'User', optional: true
  has_many :support_sessions, foreign_key: :solution_id, inverse_of: :solution, dependent: :nullify

  validates :topic, inclusion: { in: Support::Report::TOPICS }
  validates :signature, :title, :steps, presence: true
  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }

  scope :approved, -> { where(status: 'approved') }

  def self.signature_for(topic, codes) = "#{topic}|#{Array(codes).map(&:to_s).uniq.sort.join(',')}"

  def score = worked_count - failed_count

  def accounts_count = account_ids.size

  # Un usuario dijo si le funcionó. Con más fallas que aciertos (y al menos RETIRE_AFTER_FAILS) deja de sugerirse.
  def record_feedback!(worked:, account_id:)
    with_lock do
      worked ? self.worked_count += 1 : self.failed_count += 1
      self.account_ids = (account_ids + [account_id]).uniq if worked && account_id
      self.status = 'review' if status == 'approved' && failed_count >= RETIRE_AFTER_FAILS && failed_count > worked_count
      save!
    end
  end

  def approve!(by:, title: nil, steps: nil) = review!(by, 'approved', title: title, steps: steps)

  def discard!(by:) = review!(by, 'discarded')

  # Quién puede aprobar: un administrador de la cuenta dueña de «Guías de Dali» (como la moderación de la comunidad).
  def self.reviewer?(user)
    portal = Portal.find_by(slug: Assistant::GuidePublisher.portal_slug)
    portal.present? && user.present? && portal.account.administrators.exists?(id: user.id)
  end

  private

  def review!(user, status, title: nil, steps: nil)
    raise ArgumentError, 'Solo un administrador de Kontrolya puede revisar soluciones.' unless self.class.reviewer?(user)

    update!({ status: status, reviewed_by: user, reviewed_at: Time.current, title: title.presence || self.title,
              steps: steps.presence || self.steps })
  end
end
