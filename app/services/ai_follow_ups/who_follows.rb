# frozen_string_literal: true

# ¿Quién le está dando seguimiento? Para el botón «Delegar seguimiento»: si ya corre uno, se
# abre ese en vez de crear otro. Mira el Seguimiento IA y, SOLO LEYENDO, los seguimientos de
# los Agentes a medida (contact_trackings: otro motor, aquí no se cambia nada).
#
#   AiFollowUps::WhoFollows.new(account, conversations:, contact_ids:, case_ticket: nil).call
#   → { ai: AiFollowUp|nil, custom: ContactTracking|nil (agente a medida, motor 1.0), ready: ContactTracking|nil
#       (agente listo, motor 2.0: al delegar se hace a un lado, Motor2::YieldToFollowUp), custom_agents: true|false }
class AiFollowUps::WhoFollows
  LIVE_AI = %w[active paused].freeze

  def initialize(account, conversations:, contact_ids:, case_ticket: nil)
    @account = account
    @conversations = conversations
    @contact_ids = contact_ids
    @case_ticket = case_ticket
  end

  def call
    { ai: ai, custom: live_trackings.where.not(tracking_templates: { engine: Motor2::ENGINE }).first,
      ready: ready_agent,
      custom_agents: @account.tracking_templates.where.not(engine: Motor2::ENGINE).exists?(archived_at: nil) }
  end

  private

  def ai
    scope = AiFollowUp.where(account_id: @account.id, status: LIVE_AI)
    scope = @case_ticket ? scope.where(case_ticket_id: @case_ticket.id) : scope.where(conversation_id: @conversations.select(:id))
    scope.order(created_at: :desc).first
  end

  # El agente listo que de verdad atiende ESTA conversación (no otra del mismo contacto) y sigue prendido
  # (2026-12-01: antes buscaba en todas las del contacto y avisaba de un agente que aquí no estaba).
  def ready_agent
    scope = live_trackings.where(tracking_templates: { engine: Motor2::ENGINE, attending: true, archived_at: nil })
    ids = @case_ticket ? [@case_ticket.conversation_id] : @conversations.select(:id)
    scope.where(conversation_id: ids).first
  end

  def live_trackings
    ContactTracking.active_or_scheduled.joins(:tracking_template).where(account_id: @account.id, contact_id: @contact_ids)
                   .includes(:tracking_template, :conversation).order(created_at: :desc)
  end
end
