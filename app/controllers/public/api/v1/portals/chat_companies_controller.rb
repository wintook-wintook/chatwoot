# Soporte eficiente · F1 (docs/soporte_eficiente_plan.md §3): cambia la empresa de la que se habla en el chat del Centro de
# ayuda de Dali, sin perder la plática. Solo con la sesión del panel y solo a una empresa suya y activa.
#   POST /hc/:slug/chat/company   { account_id, chat_id }  → { chat_id, company: { current, options } }
class Public::Api::V1::Portals::ChatCompaniesController < Public::Api::V1::Portals::ChatsController
  def update
    return render(json: { error: 'identify' }, status: :unauthorized) unless company_switch

    chat = open_chat || new_chat
    company_switch.switch!(chat, params[:account_id])
    render json: { chat_id: chat.id, company: company_json(chat) }
  rescue PortalCommunity::CompanySwitch::NotAllowed
    render json: { error: 'company' }, status: :forbidden
  end
end
