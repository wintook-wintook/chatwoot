# frozen_string_literal: true

# Plan-Encuestas — Catálogos › Encuestas: las encuestas, cuándo se mandan (disparadores) y las reglas contra el cansancio.
#
#   GET    /surveys                 encuestas (con respuestas y disparadores), plantillas, eventos y si puede editar
#   POST   /surveys                 { survey: { name, description, questions, settings, active } } o { preset, with_trigger }
#   PATCH  /surveys/:id             · DELETE /surveys/:id (con respuestas: se desactiva)
#   PUT    /surveys/:id/triggers    { triggers: [{ id?, event, conditions, delay_minutes, active }] } la lista completa
#   GET/PATCH /surveys/settings     { max, days, skip_open_cases }   (solo el Administrador cambia)
class Api::V1::Accounts::SurveysController < Api::V1::Accounts::BaseController
  QUESTION = [:key, :type, :text, :required, :low, { options: [] }, { show_if: %i[key below] }].freeze
  SETTINGS = [:intro, :thanks, :every_days, { low: %i[case_type_id assignee user_id hours notify] }, { promoter: %i[review_url referral] }].freeze

  include RequiresCapability
  requires_capability :surveys
  before_action :check_read_access
  before_action :check_write_access, only: %i[create update destroy triggers]
  before_action :set_survey, only: %i[update destroy triggers]

  def index
    surveys = scope.ordered.includes(:survey_triggers)
    counts = SurveyResponse.where(survey_id: surveys.map(&:id)).group(:survey_id).count
    render json: { surveys: surveys.map { |s| survey_json(s, counts[s.id].to_i) }, presets: Surveys::Presets.all,
                   events: SurveyTrigger::EVENTS, can_edit: access_grant.catalog_writable?, settings: Surveys::Throttle.settings(Current.account) }
  end

  def create
    survey = if params[:preset].present?
               Surveys::Presets.create!(Current.account, params[:preset], user: current_user,
                                                                          with_trigger: ActiveModel::Type::Boolean.new.cast(params[:with_trigger]))
             else
               scope.create!(survey_params.merge(created_by: current_user))
             end
    render json: { survey: survey_json(survey, 0) }, status: :created
  rescue ActiveRecord::RecordInvalid, ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def update
    return render_errors(@survey) unless @survey.update(survey_params)

    render json: { survey: survey_json(@survey, @survey.survey_responses.count) }
  end

  def destroy
    @survey.survey_responses.exists? ? @survey.update!(active: false) : @survey.destroy!
    head :ok
  end

  # La lista completa de cuándo se manda: los que no vienen se borran.
  def triggers
    rows = Array(params[:triggers]).map do |t|
      t.permit(:id, :event, :delay_minutes, :active, conditions: %i[case_type_id column_id days_before inbox_id appointment_type_id])
    end
    SurveyTrigger.transaction do
      keep = rows.filter_map { |row| save_trigger(row).id }
      @survey.survey_triggers.where.not(id: keep).destroy_all
    end
    render json: { survey: survey_json(@survey.reload, @survey.survey_responses.count) }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def settings
    return render json: { settings: Surveys::Throttle.settings(Current.account) } if request.get?
    return render_access_denied unless access_grant.admin?

    render json: { settings: Surveys::Throttle.save!(Current.account, params.require(:settings).permit(:max, :days, :skip_open_cases).to_h) }
  end

  private

  def scope = Survey.where(account_id: Current.account.id)

  def set_survey
    @survey = scope.find(params[:id])
  end

  def survey_params
    params.require(:survey).permit(:name, :description, :active, questions: QUESTION, settings: SETTINGS)
  end

  def save_trigger(row)
    trigger = row[:id].present? ? @survey.survey_triggers.find(row[:id]) : @survey.survey_triggers.new(account: Current.account)
    trigger.update!(row.except(:id).to_h)
    trigger
  end

  def survey_json(survey, responses)
    survey.as_json(only: %i[id name description questions settings active preset public_token]).merge(
      responses: responses, public_path: survey.public_path,
      triggers: survey.survey_triggers.map { |t| t.as_json(only: %i[id event conditions delay_minutes active]) }
    )
  end

  def check_read_access
    render_access_denied if access_grant.distributor?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
