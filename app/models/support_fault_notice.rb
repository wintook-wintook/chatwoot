# Fallas conocidas · K3 (docs/dali_fallas_conocidas_plan.md): «ya quedó corregido» para UNA persona. Lo arma Support::FaultNotice y lo entrega
# Support::FaultDelivery. Una por caso, persona y corrección (fixed_at).
#   via  por dónde le llegó: bell (campanita), chat (Centro de ayuda) y el canal por el que preguntó ('WhatsApp', 'Telegram'…)
class SupportFaultNotice < ApplicationRecord
  CONTENT_MAX = 1000

  belongs_to :case_ticket
  belongs_to :account # la empresa de la persona, no la del caso
  belongs_to :user
  belongs_to :support_session, optional: true
  belongs_to :portal_chat, optional: true
  has_many :notifications, as: :primary_actor, dependent: :delete_all

  validates :content, presence: true, length: { maximum: CONTENT_MAX }

  # Lo ve la persona: nada del caso ni de los demás.
  def push_event_data = { id: id }
end
