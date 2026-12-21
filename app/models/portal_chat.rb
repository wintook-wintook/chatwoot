# Centro de ayuda · Comunidad (F5): una plática de un visitante con el chat con IA de un portal.
class PortalChat < ApplicationRecord
  belongs_to :account
  belongs_to :portal
  belongs_to :user, optional: true
  has_many :messages, -> { order(:created_at, :id) }, class_name: 'PortalChatMessage', dependent: :delete_all,
                                                      inverse_of: :portal_chat

  validates :visitor_key, presence: true

  before_validation { self.account_id ||= portal&.account_id }
end
