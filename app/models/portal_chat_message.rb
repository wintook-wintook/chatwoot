# Centro de ayuda · Comunidad (F5): una pregunta (role user) o una respuesta (role assistant) del chat del portal.
# Solo las respuestas se califican (rating up/down; el motivo solo con down). article_ids: los artículos que citó.
class PortalChatMessage < ApplicationRecord
  ROLES = %w[user assistant].freeze
  RATINGS = %w[up down].freeze

  belongs_to :portal_chat, touch: true
  belongs_to :reviewed_by, class_name: 'User', optional: true
  # Con 👎 el chat vuelve a buscar: cada intento apunta a la respuesta que no sirvió (attempt 1, 2, 3).
  belongs_to :retry_of, class_name: 'PortalChatMessage', optional: true
  # El caso que se levantó al acabarse los intentos (docs/centro_ayuda_casos_plan.md). Solo en la primera de la cadena.
  belongs_to :case_ticket, optional: true

  # De qué empresa se hablaba (docs/soporte_eficiente_plan.md F1); nil si aún no se elegía o en portales de clientes.
  belongs_to :support_account, class_name: 'Account', optional: true

  # La revisión de su cuenta de la que salió la respuesta (E3).
  belongs_to :support_session, optional: true

  # El aviso de que una falla nuestra ya quedó (Support::FaultDelivery): espera «Ya quedó» o «Sigue igual».
  belongs_to :support_fault_notice, optional: true

  # La investigación a fondo que avisa o contesta este mensaje (docs/dali_investiga_en_la_platica_plan.md I4).
  belongs_to :support_investigation, optional: true

  # La tarjeta del test del canal (Support::ChannelTester).
  belongs_to :channel_test, optional: true, inverse_of: :chat_message

  # F6: el reporte del chat. Solo respuestas; «sin respuesta» = no supo; «con 👎» = el visitante dijo que no le sirvió.
  scope :answers, -> { where(role: 'assistant') }
  scope :unanswered, -> { answers.where(answered: false) }
  scope :rated_down, -> { answers.where(rating: 'down') }
  scope :unreviewed, -> { where(reviewed_at: nil) }

  validates :role, inclusion: { in: ROLES }
  validates :content, presence: true
  validates :rating, inclusion: { in: RATINGS }, allow_nil: true
  validates :reason, length: { maximum: 1000 }

  # Este mensaje avisó «lo reviso a fondo» y todavía no hay respuesta.
  def investigating? = support_investigation&.awaited? || false

  # La pregunta que contestó esta respuesta (la última del visitante antes de ella).
  def question = question_message&.content

  def question_message
    portal_chat.messages.where(role: 'user').where('id < ?', id).order(:id).last
  end

  # Esta respuesta y los intentos anteriores que tampoco sirvieron (de la más nueva a la primera).
  def attempts_chain
    chain = [self]
    chain << chain.last.retry_of while chain.last.retry_of && chain.size <= PortalCommunity::CHAT_RETRIES.max
    chain
  end

  # ¿Se puede buscar otra respuesta? Solo la última de la plática, con 👎, que sí había contestado y sin pasar del tope.
  def retryable?(max_retries)
    # Las de soporte (F9) no se reintentan con artículos: se sigue la revisión en la plática.
    role == 'assistant' && !support && answered == true && rating == 'down' && attempt < max_retries.to_i &&
      !portal_chat.messages.exists?(['id > ?', id])
  end

  def review!(by:)
    update!(reviewed_at: Time.current, reviewed_by: by)
  end

  def rate!(value, reason)
    raise ActiveRecord::RecordInvalid, self unless role == 'assistant' && RATINGS.include?(value)

    update!(rating: value, reason: value == 'down' ? reason.to_s.strip.presence : nil)
  end
end
