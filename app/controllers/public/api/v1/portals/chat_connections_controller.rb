# Dali ve lo que pasó · L1 (docs/dali_registros_plan.md): se cortó la conexión al preguntar en el chat. El servidor no se entera (para él sí
# contestó): lo avisa el navegador cuando vuelve la red. Se guarda con la persona y la empresa de la plática; nunca lo que escribió.
#   POST /hc/:slug/chat/connection_lost  { chat_id, seconds_ago, outcome: answered | unanswered | not_sent }  → 204
# Sin sesión del panel, o si aún no se sabe de qué empresa se habla, no se guarda nada.
class Public::Api::V1::Portals::ChatConnectionsController < Public::Api::V1::Portals::ChatsController
  MAX_PER_HOUR = 20

  def create
    member = company_switch && current_member
    if member && !PortalCommunity::Limiter.exceeded?("connection_lost:#{visitor_key}", max: MAX_PER_HOUR, period: 1.hour)
      Support::ErrorEvents.connection_lost(account_user: member, resource: 'portal_chat', outcome: params[:outcome],
                                           seconds_ago: params[:seconds_ago])
    end
    head :no_content
  end

  private

  def current_member
    members = company_switch.members
    chosen = open_chat&.support_account_id
    chosen ? members.find { |member| member.account_id == chosen } : (members.first if members.one?)
  end
end
