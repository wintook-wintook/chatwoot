# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md §5): en qué bandejas contesta. Sin fila activa, el sistema se
# comporta igual que siempre. Solo bandejas de la cuenta dueña del portal de Dali (D18) y de canales donde se puede vincular.
class SupportChannelInbox < ApplicationRecord
  belongs_to :inbox
  belongs_to :changed_by, class_name: 'User', optional: true

  scope :on, -> { where(active: true) }

  validates :inbox_id, uniqueness: true
  validate :inbox_allowed, if: :active?

  # Se llama con cada mensaje que entra al sistema: una sola consulta por índice.
  def self.on?(inbox_id) = inbox_id.present? && on.exists?(inbox_id: inbox_id)

  private

  def inbox_allowed
    return if inbox.nil?

    errors.add(:inbox, 'no es de la cuenta del portal de Dali') if DaliChannels.portal&.account_id != inbox.account_id
    errors.add(:inbox, 'es de un canal donde no se puede confirmar quién escribe') if SupportChannelLink.channel_name(inbox).nil?
    errors.add(:inbox, 'ya la atiende otro agente') if DaliChannels.blocker(inbox)
  end
end
