# frozen_string_literal: true

# Academia Kontrolya — «Mi capacitación» (Inicio). Cada quien ve y mueve solo su avance.
#   GET    …/academy                                   → módulos de su rol, pasos y cómo va (Academy::Board)
#   POST   …/academy/steps/:module_key/:step_key/start → «Leer» (lección leída) o «Hazlo» (empieza a contar)
#   POST   …/academy/steps/:module_key/:step_key/check → «Revisar»: { step, found, message }
#   POST   …/academy/steps/:module_key/:step_key/confirm → «Así me sirve» (undo=1 lo deshace)
#   GET    …/academy/guides/:key                       → el texto de una guía («Ver más»)
#   GET    …/academy/steps/:module_key/:step_key/lesson → el texto de una lección (solo sus secciones)
#   PATCH  …/academy/goal { minutes }                  → objetivo diario (15, 30, 60, 120 o 240)
#   GET    …/academy/news                              → novedades (Academy::News): el globito de la barra de arriba
#   POST   …/academy/steps/:module_key/:step_key/seen  → «Ya lo vi» en una novedad
#   POST   …/academy/news/seen                         → «Marcar todas como vistas»
# ?tz= (zona del navegador) para contar «hoy» en el objetivo diario.
#   POST   …/academy/practice                          → crea su Cliente de práctica
#   DELETE …/academy/practice                          → lo borra con lo que hizo en él
class Api::V1::Accounts::AcademyController < Api::V1::Accounts::BaseController
  rescue_from Academy::Board::NotFound do |e|
    render json: { error: e.message }, status: :not_found
  end

  # ai_trial: Dali incluido (Kontrolya::AiTrial) para el aviso de días en la Bienvenida.
  def show
    render json: board_json
  end

  def start
    render json: { step: board.start(params[:module_key], params[:step_key]) }
  end

  def check
    render json: board.check(params[:module_key], params[:step_key])
  end

  def confirm
    render json: { step: board.confirm(params[:module_key], params[:step_key], undo: ActiveModel::Type::Boolean.new.cast(params[:undo])) }
  end

  def guide
    guide = Assistant::Guides.find(params[:key], access_grant)
    return render json: { error: 'Esa guía no existe' }, status: :not_found unless guide

    render json: { key: guide.key, title: guide.title, content: guide.body,
                   url: Assistant::GuidePublisher.article_url(guide.key) }.compact
  end

  def lesson
    render json: board.lesson(params[:module_key], params[:step_key])
  end

  def goal
    Academy::Goal.set!(current_user, params[:minutes])
    render json: board_json
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def news
    render json: news_service.call
  end

  def seen
    return render json: { error: 'Esa novedad no existe' }, status: :not_found unless news_service.seen!(params[:module_key], params[:step_key])

    render json: news_service.call
  end

  def seen_all
    news_service.seen_all!
    render json: news_service.call
  end

  def create_practice
    Academy::Practice.new(Current.account, current_user).create!
    render json: board_json
  end

  def destroy_practice
    Academy::Practice.new(Current.account, current_user).destroy!
    render json: board_json
  end

  private

  def board_json = board.call.merge(ai_trial: Kontrolya::AiTrial.status(Current.account))

  def board
    @board ||= Academy::Board.new(account: Current.account, user: current_user, grant: access_grant, zone: zone)
  end

  def news_service = @news_service ||= Academy::News.new(account: Current.account, user: current_user, grant: access_grant)

  def zone
    ActiveSupport::TimeZone[params[:tz].to_s] || Time.zone
  end
end
