# Soporte eficiente · Test del canal (docs/soporte_eficiente_plan.md): la tarjeta de una respuesta de SU plática. Solo con la
# sesión del panel y siendo HOY Administrador de la empresa de la bandeja.
#   POST /hc/:slug/chat/messages/:id/channel_test/start | check | cancel
#   → { test:, message: } message: lo que dice Dali al terminar (una sola vez; nil mientras)
class Public::Api::V1::Portals::ChatChannelTestsController < Public::Api::V1::Portals::ChatsController
  before_action :set_test

  def start
    tester.start!
    render_test
  rescue Support::ChannelTester::Refused => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def check
    render_test(tester.advance! ? PortalCommunity::ChannelTestCard.notice!(@test) : nil)
  end

  def cancel
    tester.cancel!
    render_test
  end

  private

  def tester = @tester ||= Support::ChannelTester.new(@test)

  def set_test
    return render(json: { error: 'identify' }, status: :unauthorized) unless support_user

    @test = visitor_answer&.channel_test
    return head(:not_found) unless @test&.user_id == support_user.id

    head(:forbidden) unless admin_today?
  end

  def admin_today?
    member = support_user.account_users.find_by(account_id: @test.account_id)
    member.present? && member.account.active? && Access::Grant.for(member).admin?
  end

  def render_test(notice = nil)
    render json: { test: PortalCommunity::ChannelTestCard.json(@test.reload), message: notice && messages_json([notice]).first }
  end
end
