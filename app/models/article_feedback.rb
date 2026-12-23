# Centro de ayuda · Comunidad (F3): «¿Te sirvió este artículo?». Una respuesta por persona y artículo
# (se puede cambiar). El motivo solo se guarda con 👎.
class ArticleFeedback < ApplicationRecord
  VALUES = %w[up down].freeze
  REASON_MAX = 1000

  belongs_to :account
  belongs_to :portal
  belongs_to :article
  belongs_to :user, optional: true

  before_validation :normalize

  validates :value, inclusion: { in: VALUES }
  validates :voter_key, presence: true, uniqueness: { scope: :article_id }
  validates :reason, length: { maximum: REASON_MAX }

  scope :down, -> { where(value: 'down') }

  private

  def normalize
    self.reason = value == 'down' ? reason.to_s.strip.presence : nil
    self.account_id ||= portal&.account_id
  end
end
