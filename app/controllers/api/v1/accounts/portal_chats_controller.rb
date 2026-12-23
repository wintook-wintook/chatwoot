# Soporte eficiente · E3 (docs/soporte_eficiente_plan.md §3 bis): las pláticas del chat del portal, para el equipo. Solo lectura
# y con el mismo permiso que moderar comentarios.
#   GET …/portals/:portal_id/chats?q=&result=&from=&to=&page=
#   GET …/portals/:portal_id/chats/:id
class Api::V1::Accounts::PortalChatsController < Api::V1::Accounts::BaseController
  before_action :portal
  before_action :check_authorization

  def index
    found = archive.list(params.permit(:q, :result, :from, :to), page: params[:page])
    render json: { payload: found[:chats], meta: { total: found[:total], per_page: PortalCommunity::ChatArchive::PER_PAGE } }
  end

  def show
    chat = archive.find(params[:id])
    render json: { chat: archive.row(chat), messages: archive.messages(chat) }
  end

  private

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(@portal, :index?, policy_class: PortalCommentPolicy)
  end

  def archive = @archive ||= PortalCommunity::ChatArchive.new(@portal)
end
