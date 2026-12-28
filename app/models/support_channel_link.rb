# == Schema Information
#
# Table name: support_channel_links
#
#  id               :bigint           not null, primary key
#  last_used_at     :datetime         not null
#  revoked_at       :datetime
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  contact_inbox_id :bigint           not null
#  source_id        :string           not null
#  user_id          :bigint           not null
#
# Indexes
#
#  index_support_channel_links_current     (contact_inbox_id) UNIQUE WHERE (revoked_at IS NULL)
#  index_support_channel_links_on_user_id  (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (contact_inbox_id => contact_inboxes.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
# Dali Soporte por canales · C1 (docs/dali_soporte_canales_plan.md §3): el usuario del sistema que escribe desde un canal, probado con un
# código de su sesión (PortalCommunity::ChannelLinker). Caduca a los 90 días sin uso (D20) y se puede desvincular.
#   SupportChannelLink.user_for(contact_inbox) → User o nil
class SupportChannelLink < ApplicationRecord
  EXPIRES_AFTER = 90.days
  TOUCH_EVERY = 1.hour
  # Solo canales donde la plataforma confirma quién escribe: en correo y SMS el remitente se puede falsificar.
  CHANNELS = { 'Channel::Telegram' => 'Telegram', 'Channel::Whatsapp' => 'WhatsApp', 'Channel::FacebookPage' => 'Messenger',
               'Channel::Instagram' => 'Instagram', 'Channel::Tiktok' => 'TikTok', 'Channel::Line' => 'LINE' }.freeze

  belongs_to :contact_inbox
  belongs_to :user

  scope :current, -> { where(revoked_at: nil).where('support_channel_links.last_used_at > ?', EXPIRES_AFTER.ago) }

  def self.channel_name(inbox)
    return 'WhatsApp' if inbox.channel_type == 'Channel::TwilioSms' && inbox.channel.medium == 'whatsapp'

    CHANNELS[inbox.channel_type]
  end

  # Un grupo entra como un solo contacto: ahí nadie es «la persona».
  def self.group?(contact_inbox)
    contact_inbox.source_id.include?('@g.us') || contact_inbox.contact.email == contact_inbox.source_id
  end

  # Se pregunta en cada mensaje: si se desvinculó, caducó, cambió el número o ya no está en ninguna empresa, no hay usuario.
  def self.user_for(contact_inbox)
    link = current.find_by(contact_inbox_id: contact_inbox.id, source_id: contact_inbox.source_id)
    return if link.nil? || group?(contact_inbox) || !link.user.account_users.exists?

    link.update!(last_used_at: Time.current) if link.last_used_at < TOUCH_EVERY.ago
    link.user
  end

  def revoke! = update!(revoked_at: Time.current)

  def as_row
    { id: id, channel: self.class.channel_name(contact_inbox.inbox), who: who, linked_at: created_at.to_i, last_used_at: last_used_at.to_i }
  end

  private

  # Un teléfono, solo con sus últimos 4; en los demás, su nombre en ese canal.
  def who
    digits = source_id.delete('^0-9')
    self.class.channel_name(contact_inbox.inbox) == 'WhatsApp' ? "····#{digits.last(4)}" : contact_inbox.contact.name.to_s.truncate(40)
  end
end
