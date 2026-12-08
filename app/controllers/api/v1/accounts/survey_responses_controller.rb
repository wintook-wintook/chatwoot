# frozen_string_literal: true

# Plan-Encuestas — las respuestas, lo que se manda a mano y los resultados.
#
#   GET  /survey_responses?contact_id=&organization_id=&case_ticket_id=&survey_id=&low=1&page=   la lista (ficha del cliente)
#   POST /survey_responses   { survey_id, contact_id, case_ticket_id?, answers: { key => valor } }   entrevista: la llena el equipo
#   POST /survey_responses/invite   { survey_id, contact_id, case_ticket_id?, send: true|false } → la liga (y la manda)
#   GET  /survey_responses/results?from=&to=&survey_id=&user_id=   Surveys::Report (quien no ve todo: solo lo que lo califica)
#   POST /survey_responses/diagnosis { contact_id }   Surveys::ContactDiagnosis (2026-12-08): el diagnóstico con IA del cliente;
#        en el index con contact_id va el último guardado (diagnosis)
class Api::V1::Accounts::SurveyResponsesController < Api::V1::Accounts::BaseController
  PER_PAGE = 30
  SEES_ALL = %w[all view].freeze

  include RequiresCapability
  requires_capability :surveys
  before_action :check_access

  def index
    list = filtered.recent.includes(:survey, :evaluated_user, :created_by).page(params[:page]).per(PER_PAGE)
    render json: { responses: list.map { |r| response_json(r) }, total: list.total_count, pending: pending_invitations,
                   diagnosis: stored_diagnosis, questions: survey_questions(list) }
  end

  def diagnosis
    contact = Current.account.contacts.find(params[:contact_id])
    service = Surveys::ContactDiagnosis.new(account: Current.account)
    return render json: { error: I18n.t('surveys.diagnosis.no_ai') }, status: :unprocessable_entity unless service.available?

    result = service.call(contact)
    return render json: { error: I18n.t('surveys.diagnosis.failed') }, status: :unprocessable_entity unless result

    render json: { diagnosis: result }
  end

  def create
    survey = surveys.find(params[:survey_id])
    contact = Current.account.contacts.find(params[:contact_id])
    ticket = case_ticket
    response = Surveys::Recorder.new(survey, answers, channel: 'interview', contact: contact, case_ticket: ticket,
                                                      created_by: current_user, source: ticket).call
    render json: { response: response_json(response) }, status: :created
  rescue Surveys::Recorder::Invalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def invite
    ticket = case_ticket
    send_it = ActiveModel::Type::Boolean.new.cast(params[:send])
    invitation = Surveys::Inviter.new(surveys.find(params[:survey_id]), Current.account.contacts.find(params[:contact_id]),
                                      source: ticket, case_ticket: ticket, manual: true, deliver: send_it, evaluated_user: ticket&.assignee).call
    invitation.update!(status: :pending) if invitation.scheduled? && !send_it
    render json: { url: invitation.url, status: invitation.status, channel: invitation.channel }
  end

  def results
    report = Surveys::Report.new(Current.account, from: date(:from), to: date(:to)&.end_of_day, survey_id: params[:survey_id],
                                                  evaluated_user_id: params[:user_id], user_ids: (sees_all? ? nil : [current_user.id]))
    render json: report.call.merge(sees_all: sees_all?)
  end

  private

  def surveys = Survey.active.where(account_id: Current.account.id)

  def case_ticket = params[:case_ticket_id].presence && Current.account.case_tickets.find(params[:case_ticket_id])

  def answers = params[:answers].respond_to?(:to_unsafe_h) ? params[:answers].to_unsafe_h : params[:answers].to_h

  def filtered
    scope = SurveyResponse.where(account_id: Current.account.id)
    scope = own(scope) unless sees_all? || %i[contact_id organization_id case_ticket_id].any? { |key| params[key].present? }
    %i[contact_id organization_id case_ticket_id survey_id].each { |key| scope = scope.where(key => params[key]) if params[key].present? }
    scope = scope.where(low: true) if params[:low].present?
    scope
  end

  def own(scope) = scope.where(evaluated_user_id: current_user.id).or(scope.where(created_by_id: current_user.id))

  # Lo que se mandó y no ha contestado (para copiar su liga y mandarla a mano).
  def stored_diagnosis
    contact = params[:contact_id].present? && Current.account.contacts.find_by(id: params[:contact_id])
    contact ? Surveys::ContactDiagnosis.new(account: Current.account).stored(contact) : nil
  end

  # Las opciones de las preguntas de opción (para enseñar el texto de lo que eligió): { survey_id => { key => pregunta } }.
  def survey_questions(list)
    list.filter_map(&:survey).uniq.to_h { |s| [s.id, s.questions.index_by { |q| q['key'] }] }
  end

  def pending_invitations
    return [] if params[:contact_id].blank?

    SurveyInvitation.where(account_id: Current.account.id, contact_id: params[:contact_id], status: %i[pending sent scheduled])
                    .includes(:survey).order(created_at: :desc).limit(5)
                    .map { |i| { id: i.id, survey: i.survey.name, status: i.status, url: i.url, created_at: i.created_at } }
  end

  def response_json(response)
    response.as_json(only: %i[id survey_id contact_id organization_id case_ticket_id channel answers nps ces band low comment sentiment
                              themes recovery_case_id answered_at]).merge(
                                csat: response.csat&.to_f, survey: response.title, evaluated_user: response.evaluated_user&.name,
                                created_by: response.created_by&.name
                              )
  end

  # Ve todo quien tiene Clientes o Servicio en «Todo» o «Ver» (y el Administrador); los demás, lo que los califica.
  def sees_all? = access_grant.admin? || %i[clients service].any? { |area| SEES_ALL.include?(access_grant.level(area)) }

  def check_access
    render_access_denied if access_grant.distributor?
  end

  def date(key)
    params[key].present? ? Time.zone.parse(params[key].to_s) : nil
  rescue ArgumentError
    nil
  end
end
