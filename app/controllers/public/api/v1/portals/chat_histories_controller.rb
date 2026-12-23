# Soporte eficiente · E2 (docs/soporte_eficiente_plan.md §3 bis): «Historial» del chat del Centro de ayuda. Cada quien, las
# suyas. Quitar una solo la esconde a esa persona (D14); el equipo y su caso la conservan.
#   GET    /hc/:slug/chat/history?q=&page=
#   PATCH  /hc/:slug/chat/history/:id   { title }
#   DELETE /hc/:slug/chat/history/:id
class Public::Api::V1::Portals::ChatHistoriesController < Public::Api::V1::Portals::ChatsController
  before_action :require_visitor
  before_action :require_chat, only: %i[update destroy]

  def index
    render json: history.list(query: params[:q].to_s.first(100), page: params[:page])
  end

  def update
    title = params[:title].to_s.squish.first(PortalChat::TITLE_MAX)
    return render(json: { error: 'title' }, status: :unprocessable_entity) if title.blank?

    @listed.update!(title: title)
    render json: { id: @listed.id, title: @listed.title }
  end

  def destroy
    @listed.update!(hidden_at: Time.current)
    head :ok
  end

  private

  def require_visitor
    render(json: { error: 'identify' }, status: :unauthorized) if @visitor.nil?
  end

  def require_chat
    @listed = history.find(params[:id])
    head(:not_found) if @listed.nil?
  end
end
