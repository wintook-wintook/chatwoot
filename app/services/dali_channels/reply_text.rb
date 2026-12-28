# Dali Soporte por canales · C3: de la respuesta guardada (PortalChatMessage) a lo que se manda: { text:, items: }.
# Las opciones van en botones si el canal los tiene y caben enteras; si no, con números.
class DaliChannels::ReplyText
  # Donde se saca el código para vincularse.
  def self.link_url(portal) = "#{DaliChannels::Format.base}/hc/#{portal.slug}/#{portal.default_locale}#preguntale"

  # invite: agrega cómo vincularse, con ese texto (:invite o :invite_check).
  def initialize(reply, inbox:, invite: nil)
    @reply = reply
    @format = DaliChannels::Format.new(inbox)
    @invite = invite
  end

  def call
    body = join(@format.text(@reply.content), (invitation if @invite))
    items = @format.buttons(@reply.choices, body)
    return { text: body, items: items } if items || @reply.choices.empty?

    { text: join(body, DaliChannels::Choices.numbered(@reply.choices), I18n.t("#{DaliChannels::Turn::SCOPE}.pick")), items: nil }
  end

  private

  def join(*parts) = parts.compact_blank.join("\n\n")

  def invitation = I18n.t("#{DaliChannels::Turn::SCOPE}.#{@invite}", url: self.class.link_url(@reply.portal_chat.portal))
end
