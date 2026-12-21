# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0). Pestaña «Foro» del portal.
#   GET   …/portals/:portal_id/forum        configuración (sin la llave) + categorías del portal para ligar
#   PATCH …/portals/:portal_id/forum        guarda la configuración
#   POST  …/portals/:portal_id/forum/test   «Probar conexión»: lee las categorías del foro (con lo escrito o lo guardado)
#   POST  …/portals/:portal_id/forum/run    «Traer ahora» en segundo plano (F4); force_topic_ids: los omitidos a forzar
# Solo administradores, como editar el portal.
class Api::V1::Accounts::PortalForumsController < Api::V1::Accounts::BaseController
  before_action :portal
  before_action :check_authorization

  def show
    render json: forum_json
  end

  def update
    @portal.update_forum!(forum_params)
    render json: forum_json
  rescue ActiveRecord::RecordInvalid
    render json: { error: @portal.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  def test
    client = PortalForum::Client.new(params[:url].presence || @portal.forum['url'],
                                     api_key: params[:api_key].presence || @portal.forum_api_key,
                                     api_username: params[:api_username].presence || @portal.forum['api_username'])
    render json: { categories: client.categories }
  rescue PortalForum::Client::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def run
    return render(json: { error: I18n.t('portal_forum.not_ready') }, status: :unprocessable_entity) unless @portal.forum_configured?

    started = PortalForum::ImportJob.start(@portal, force_topic_ids: Array(params[:force_topic_ids]))
    return render(json: { error: I18n.t('portal_forum.already_running') }, status: :conflict) unless started

    render json: forum_json, status: :accepted
  end

  private

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(@portal, :update?)
  end

  def forum_params
    params.require(:forum).permit(:url, :api_username, :api_key, :clear_api_key, :status, :author_id, :nightly,
                                  categories: [:forum_id, :name, :category_id])
  end

  def forum_json
    { forum: @portal.forum.merge('api_key_set' => @portal.forum_api_key?),
      last_run: @portal.forum_last_run,
      running: PortalForum::ImportJob.running?(@portal.id),
      available: @portal.dali_portal?,
      portal_categories: portal_categories }
  end

  def portal_categories
    @portal.categories.where(locale: @portal.default_locale).order(:position, :id).map { |c| { id: c.id, name: c.name } }
  end
end
