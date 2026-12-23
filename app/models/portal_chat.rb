# Centro de ayuda · Comunidad (F5): una plática de un visitante con el chat con IA de un portal.
class PortalChat < ApplicationRecord
  belongs_to :account
  belongs_to :portal
  belongs_to :user, optional: true
  # Agente de soporte · F9: de qué empresa se habla y la revisión en curso (docs/agente_soporte_plan.md).
  belongs_to :support_account, class_name: 'Account', optional: true
  belongs_to :support_session, optional: true
  has_many :messages, -> { order(:created_at, :id) }, class_name: 'PortalChatMessage', dependent: :delete_all,
                                                      inverse_of: :portal_chat

  validates :visitor_key, presence: true

  before_validation { self.account_id ||= portal&.account_id }

  # Lo que el modelo puede leer: los mensajes desde el último cambio de empresa (docs/soporte_eficiente_plan.md F1), para
  # no contestar de una empresa con datos de otra. Los que no son de ninguna (dudas antes de elegir) sí cuentan.
  def current_history(list = messages.to_a)
    list.reverse.take_while { |message| [nil, support_account_id].include?(message.support_account_id) }.reverse
  end

  # Una respuesta (con la empresa de la que se habla, si no se dice otra) y una pregunta más en la cuenta.
  def save_answer!(**attrs)
    update!(questions_count: questions_count + 1)
    messages.create!(role: 'assistant', author_name: portal.chat_agent_name, support_account_id: support_account_id, **attrs)
  end
end
