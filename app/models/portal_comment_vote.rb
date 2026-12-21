# Centro de ayuda · Comunidad (F3): un 👍 de una persona a un comentario publicado.
class PortalCommentVote < ApplicationRecord
  belongs_to :portal_comment, counter_cache: :votes_count

  validates :voter_key, presence: true, uniqueness: { scope: :portal_comment_id }
end
