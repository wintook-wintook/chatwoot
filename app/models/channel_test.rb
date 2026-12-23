# Soporte eficiente · Test del canal (docs/soporte_eficiente_plan.md). Lo mueve Support::ChannelTester.
#   status          ready (la tarjeta, nada ha salido) → running → done | cancelled
#   mode            send_first (correo: Dali escribe a la persona y espera su respuesta)
#                   receive_first (los demás: la persona escribe la clave al canal y Dali contesta ahí)
#   send_status     pending · sending · accepted (el proveedor lo aceptó) · delivered · failed · unconfirmed · skipped
#   receive_status  pending · received · missed
class ChannelTest < ApplicationRecord
  STATUSES = %w[ready running done cancelled].freeze
  MODES = %w[send_first receive_first].freeze
  WAIT = 10.minutes

  belongs_to :account
  belongs_to :inbox
  belongs_to :user
  belongs_to :conversation, optional: true
  belongs_to :outbound_message, class_name: 'Message', optional: true
  belongs_to :inbound_message, class_name: 'Message', optional: true
  has_one :chat_message, class_name: 'PortalChatMessage', dependent: :nullify, inverse_of: :channel_test

  validates :status, inclusion: { in: STATUSES }
  validates :mode, inclusion: { in: MODES }

  def ready? = status == 'ready'
  def running? = status == 'running'
  def deadline = started_at && (started_at + WAIT)

  # EmailReplyWorker: el servidor de correo aceptó el mensaje. (El source_id del correo se pone antes de mandarlo: no prueba nada.)
  def self.email_accepted!(message)
    where(outbound_message_id: message.id, send_status: 'sending').find_each { |test| test.update!(send_status: 'accepted') }
  end
end
