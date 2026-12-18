# frozen_string_literal: true

# Liga de prueba de un agente (2026-12-18) — «Compartir prueba» en el probador del agente:
#   GET   agent_demo_links?agent_id=     las ligas del agente (o todas)
#   POST  agent_demo_links               { agent_id, days, name, max_messages }
#   PATCH agent_demo_links/:id           { days } alarga · { active } apaga o prende
# Solo administradores (como la ficha del agente).
class Api::V1::Accounts::AgentDemoLinksController < Api::V1::Accounts::BaseController
  before_action :require_admin

  def index
    links = Current.account.agent_demo_links.includes(:tracking_template, :created_by).recent_first
    links = links.where(tracking_template_id: params[:agent_id]) if params[:agent_id].present?
    render json: { links: links.limit(100).map { |link| AgentDemos::Links.json(link) }, default_days: AgentDemos::Links::DEFAULT_DAYS,
                   inbox_id: AgentDemos::Inbox.id_for(Current.account) }
  end

  def create
    template = Current.account.tracking_templates.find(params[:agent_id])
    link = AgentDemos::Links.create!(template, user: current_user, days: params[:days], name: params[:name],
                                               max_messages: params[:max_messages])
    render json: { link: AgentDemos::Links.json(link) }, status: :created
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    render json: { error: e.respond_to?(:record) ? e.record.errors.full_messages.to_sentence : e.message }, status: :unprocessable_entity
  end

  def update
    link = AgentDemos::Links.update!(Current.account.agent_demo_links.find(params[:id]), days: params[:days], active: params[:active])
    render json: { link: AgentDemos::Links.json(link) }
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    render json: { error: e.respond_to?(:record) ? e.record.errors.full_messages.to_sentence : e.message }, status: :unprocessable_entity
  end

  private

  def require_admin
    render_access_denied unless access_grant.admin?
  end
end
