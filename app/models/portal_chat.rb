# Centro de ayuda · Comunidad (F5): una plática de un visitante con el chat con IA de un portal.
class PortalChat < ApplicationRecord
  belongs_to :account
  belongs_to :portal
  belongs_to :user, optional: true
  # Agente de soporte · F9: de qué empresa se habla y la revisión en curso (docs/agente_soporte_plan.md).
  belongs_to :support_account, class_name: 'Account', optional: true
  belongs_to :support_session, optional: true
  belongs_to :conversation, optional: true # si llegó por un canal (docs/dali_soporte_canales_plan.md C2)
  has_many :messages, -> { order(:created_at, :id) }, class_name: 'PortalChatMessage', dependent: :delete_all,
                                                      inverse_of: :portal_chat

  TITLE_MAX = 80
  RETENTION = 12.months # D13: desde el último mensaje; las que tienen caso se quedan
  CASE = <<~SQL.squish.freeze
    EXISTS (SELECT 1 FROM support_sessions s WHERE s.id = portal_chats.support_session_id AND s.case_ticket_id IS NOT NULL)
    OR EXISTS (SELECT 1 FROM portal_chat_messages m LEFT JOIN support_sessions s ON s.id = m.support_session_id
               WHERE m.portal_chat_id = portal_chats.id AND (m.case_ticket_id IS NOT NULL OR s.case_ticket_id IS NOT NULL))
  SQL

  validates :visitor_key, presence: true

  scope :with_case, -> { where(CASE) }
  scope :expired, lambda {
    where('COALESCE(portal_chats.last_message_at, portal_chats.created_at) < ?', RETENTION.ago).where("NOT (#{CASE})")
  }

  before_validation { self.account_id ||= portal&.account_id }

  # Lo que el modelo puede leer: los mensajes desde el último cambio de empresa (docs/soporte_eficiente_plan.md F1), para
  # no contestar de una empresa con datos de otra. Los que no son de ninguna (dudas antes de elegir) sí cuentan.
  def current_history(list = messages.to_a)
    list.reverse.take_while { |message| [nil, support_account_id].include?(message.support_account_id) }.reverse
  end

  # 'WhatsApp', 'Telegram'… si llegó por un canal; nil si fue en el Centro de ayuda.
  def channel_name = conversation && SupportChannelLink.channel_name(conversation.inbox)

  # La plática completa para el equipo (E3), para ponerla en su caso.
  def team_url
    "#{ENV.fetch('FRONTEND_URL', '')}/app/accounts/#{portal.account_id}/portals/#{portal.slug}/community?tab=chats&chat=#{id}"
  end

  # Los de una empresa (y los de antes de elegir): lo que lleva un caso (docs/soporte_eficiente_plan.md F2).
  def company_messages(company_id = support_account_id) = messages.where(support_account_id: [nil, company_id].uniq)

  # Una pregunta; la primera le da título a la plática en el historial (E2).
  def save_question!(content, author_name:)
    update!(title: title.presence || content.squish.truncate(TITLE_MAX), last_message_at: Time.current)
    messages.create!(role: 'user', author_name: author_name, content: content, support_account_id: support_account_id)
  end

  # Algo que dice Dali sin que le pregunten (terminó una prueba, ya quedó una falla): no cuenta como pregunta.
  def save_notice!(content:, choices:, support_account_id:, **attrs)
    update!(last_message_at: Time.current)
    messages.create!(role: 'assistant', author_name: portal.chat_agent_name, content: content, choices: choices, answered: true, support: true,
                     support_account_id: support_account_id, **attrs)
  end

  # Una respuesta (con la empresa de la que se habla, si no se dice otra) y una pregunta más en la cuenta.
  def save_answer!(**attrs)
    update!(questions_count: questions_count + 1, last_message_at: Time.current)
    session_id = support_session_id if attrs[:support]
    messages.create!(role: 'assistant', author_name: portal.chat_agent_name, support_account_id: support_account_id,
                     support_session_id: session_id, **attrs)
  end
end
