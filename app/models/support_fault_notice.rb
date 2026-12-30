# Fallas conocidas · K3 (docs/dali_fallas_conocidas_plan.md): «ya quedó corregido» para UNA persona. Lo arma Support::FaultNotice y lo entrega
# Support::FaultDelivery. Una por caso, persona y corrección (fixed_at).
#   answer  lo que contestó: worked («Ya quedó») o still («Sigue igual», PortalCommunity::FaultReply); nil si no ha dicho nada
#   via  por dónde le llegó: bell (campanita), chat (Centro de ayuda) y el canal por el que preguntó ('WhatsApp', 'Telegram'…)
class SupportFaultNotice < ApplicationRecord
  CONTENT_MAX = 1000
  ANSWERS = %w[worked still].freeze

  belongs_to :case_ticket
  belongs_to :account # la empresa de la persona, no la del caso
  belongs_to :user
  belongs_to :support_session, optional: true
  belongs_to :portal_chat, optional: true
  has_many :notifications, as: :primary_actor, dependent: :delete_all

  validates :answer, inclusion: { in: ANSWERS }, allow_nil: true
  validates :content, presence: true, length: { maximum: CONTENT_MAX }

  def answer!(value) = update!(answer: value, answered_at: Time.current)

  # Lo ve la persona: nada del caso ni de los demás.
  def push_event_data = { id: id }
end
