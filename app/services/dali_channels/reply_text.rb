# Dali Soporte por canales · C2: la respuesta como texto de un mensaje. En el canal no hay botones todavía (C3): las opciones van
# en lista y se contesta con sus palabras; las ligas a las guías, con la dirección completa.
class DaliChannels::ReplyText
  LINK = /\[([^\]]+)\]\(([^)\s]+)\)/

  # reply: PortalChatMessage. invite: agrega cómo vincularse.
  def initialize(reply, invite: false)
    @reply = reply
    @invite = invite
  end

  def to_s = [plain(@reply.content), options, (invitation if @invite)].compact_blank.join("\n\n")

  private

  def plain(content) = content.to_s.gsub(LINK) { "#{Regexp.last_match(1)}: #{full(Regexp.last_match(2))}" }

  def full(url) = url.start_with?('/') ? "#{base}#{url}" : url

  def base = ENV.fetch('FRONTEND_URL', '').chomp('/')

  def options = @reply.choices.map { |choice| "• #{choice}" }.join("\n")

  def invitation
    portal = @reply.portal_chat.portal
    I18n.t("#{DaliChannels::Turn::SCOPE}.invite", url: "#{base}/hc/#{portal.slug}/#{portal.default_locale}#preguntale")
  end
end
