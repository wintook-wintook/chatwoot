# Dali Soporte por canales · C4 (docs/dali_soporte_canales_plan.md §5): lo que enseña y guarda la pestaña «Dali Soporte» de una bandeja.
#   .available?          la cuenta es la del portal de Dali (D18) y el canal confirma quién escribe
#   .switch!(active, by) la activa o la apaga y anota quién y cuándo; ActiveRecord::RecordInvalid si otro agente la atiende
class DaliChannels::InboxSettings
  LINKS = 50

  # Las bandejas activas, para el Centro de ayuda (Comunidad › Chat).
  def self.active_rows
    SupportChannelInbox.on.includes(inbox: :channel).order(:id).map do |row|
      { id: row.inbox_id, name: row.inbox.name, channel: SupportChannelLink.channel_name(row.inbox) }
    end
  end

  def initialize(inbox)
    @inbox = inbox
    @portal = DaliChannels.portal
  end

  def available? = @portal.present? && @portal.account_id == @inbox.account_id && SupportChannelLink.channel_name(@inbox).present?

  def switch!(active, by)
    record.update!(active: active, changed_by: by, changed_at: Time.current)
  end

  def as_json(*)
    return { available: false } unless available?

    { available: true, active: record.active, answering: record.active && DaliChannels.ready?(@inbox), blocker: DaliChannels.blocker(@inbox),
      chat_enabled: @portal.community_enabled?(:chat), agent_name: @portal.chat_agent_name, channel: SupportChannelLink.channel_name(@inbox),
      link_url: DaliChannels::ReplyText.link_url(@portal), changed_by: record.changed_by&.name, changed_at: record.changed_at&.to_i,
      questions_today: questions_today, linked: links.count, links: link_rows }
  end

  def links = SupportChannelLink.current.joins(:contact_inbox).where(contact_inboxes: { inbox_id: @inbox.id })

  private

  def record = @record ||= SupportChannelInbox.find_or_initialize_by(inbox: @inbox)

  def link_rows
    links.includes(:user, contact_inbox: %i[contact inbox]).order(last_used_at: :desc).limit(LINKS)
         .map { |link| link.as_row.merge(user: link.user.name, email: link.user.email) }
  end

  def questions_today
    today = Time.current.in_time_zone('America/Mexico_City').beginning_of_day
    PortalChatMessage.joins(portal_chat: :conversation).where(role: 'user', created_at: today.., conversations: { inbox_id: @inbox.id }).count
  end
end
