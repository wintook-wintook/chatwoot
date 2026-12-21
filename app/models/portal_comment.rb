# == Schema Information
#
# Table name: portal_comments
#
#  id              :bigint           not null, primary key
#  author_email    :string
#  author_name     :string           not null
#  body            :text             not null
#  kind            :string           default("opinion"), not null
#  moderated_at    :datetime
#  solution        :boolean          default(FALSE), not null
#  status          :string           default("pending"), not null
#  votes_count     :integer          default(0), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  article_id      :bigint           not null
#  moderated_by_id :bigint
#  parent_id       :bigint
#  portal_id       :bigint           not null
#  user_id         :bigint
#
# Indexes
#
#  index_portal_comments_on_account_id                            (account_id)
#  index_portal_comments_on_article_id_and_status_and_created_at  (article_id,status,created_at)
#  index_portal_comments_on_parent_id                             (parent_id)
#  index_portal_comments_on_portal_id_and_status                  (portal_id,status)
#  index_portal_comments_on_user_id                               (user_id)
#
# Centro de ayuda · Comunidad (F1). Comentario de un visitante al final de un artículo del portal público.
# Texto plano siempre (nunca HTML). Las respuestas son de un solo nivel. El correo del autor nunca se muestra.
class PortalComment < ApplicationRecord
  KINDS = %w[opinion suggestion solution question].freeze
  STATUSES = %w[pending approved rejected hidden].freeze
  BODY_MAX = 2000

  belongs_to :account
  belongs_to :portal
  belongs_to :article
  belongs_to :parent, class_name: 'PortalComment', optional: true
  belongs_to :user, optional: true
  belongs_to :moderated_by, class_name: 'User', optional: true
  has_many :votes, class_name: 'PortalCommentVote', dependent: :delete_all
  has_many :replies, class_name: 'PortalComment', foreign_key: :parent_id, dependent: :destroy, inverse_of: :parent

  before_validation :normalize

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :body, presence: true, length: { minimum: 3, maximum: BODY_MAX }
  validates :author_name, presence: true, length: { maximum: 80 }
  validate :author_known
  validate :parent_fits

  scope :approved, -> { where(status: 'approved') }
  scope :pending, -> { where(status: 'pending') }
  scope :top_level, -> { where(parent_id: nil) }
  scope :chronological, -> { order(:created_at, :id) }

  # «Laura Martínez» → «Laura M.»: nunca el apellido completo ni el correo a la vista.
  def public_author
    first, last = author_name.to_s.split(/\s+/, 2)
    last.present? ? "#{first} #{last[0].upcase}." : first.to_s
  end

  # Centro de ayuda · Comunidad (F2). Marcar «solución» también lo publica; rechazar u ocultar le quita la marca.
  def moderate!(by:, status: nil, solution: nil)
    self.status = status.to_s if status.present?
    self.solution = ActiveModel::Type::Boolean.new.cast(solution) == true unless solution.nil?
    self.status = 'approved' if self.solution && status.blank?
    self.solution = false unless self.status == 'approved'
    self.moderated_by = by
    self.moderated_at = Time.current
    save!
  end

  def written_by?(visitor)
    return false if visitor.nil?
    return user_id == visitor.user_id if visitor.user_id

    author_email.present? && author_email == visitor.email
  end

  private

  def normalize
    self.body = body.to_s.gsub(/\r\n?/, "\n").strip.gsub(/\n{3,}/, "\n\n")
    self.author_name = author_name.to_s.squish
    self.author_email = author_email.to_s.strip.downcase.presence
    self.kind = 'opinion' if parent_id.present?
    self.account_id ||= portal&.account_id
  end

  def author_known
    errors.add(:base, 'sin autor') if user_id.blank? && author_email.blank?
  end

  def parent_fits
    return if parent.nil?

    errors.add(:parent, 'otro artículo') if parent.article_id != article_id
    errors.add(:parent, 'solo un nivel') if parent.parent_id.present?
  end
end
