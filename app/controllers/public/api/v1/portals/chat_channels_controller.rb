# Dali Soporte por canales · C1 (docs/dali_soporte_canales_plan.md §3): «Usar Dali en tus canales» del chat del Centro de ayuda. Solo con
# la sesión del panel y cada quien los suyos.
#   GET    /hc/:slug/chat/channels        → { enabled, links }
#   POST   /hc/:slug/chat/channels/code   → { code, minutes, targets }  targets: a dónde mandarlo (SupportChannelInbox.targets)
#   DELETE /hc/:slug/chat/channels/:id    desvincula
class Public::Api::V1::Portals::ChatChannelsController < Public::Api::V1::Portals::ChatsController
  before_action :require_support_user
  before_action :no_store

  def index
    render json: { enabled: enabled?, links: links.map(&:as_row) }
  end

  def code
    return head(:not_found) unless enabled?

    code = PortalCommunity::ChannelLinker.issue(support_user)
    return render(json: { error: 'too_many' }, status: :too_many_requests) if code.nil?

    render json: { code: code, minutes: PortalCommunity::ChannelLinker::TTL.in_minutes.to_i, targets: SupportChannelInbox.targets }
  end

  def destroy
    link = links.find_by(id: params[:id])
    return head(:not_found) if link.nil?

    link.revoke!
    head :ok
  end

  private

  def enabled? = PortalCommunity::ChannelLinker.enabled?(@portal)

  def links = SupportChannelLink.current.where(user_id: support_user.id).includes(contact_inbox: %i[contact inbox]).order(created_at: :desc)

  def require_support_user
    render(json: { error: 'identify' }, status: :unauthorized) unless @portal.dali_portal? && support_user
  end

  def no_store = response.headers['Cache-Control'] = 'no-store'
end
