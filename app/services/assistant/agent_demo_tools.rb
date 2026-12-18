# frozen_string_literal: true

# Asistente (Dali) — «Dame una liga de prueba del agente de prospectos por 7 días». Solo administradores, como
# «Compartir prueba» en el probador del agente. Se incluye en Assistant::Tools; lo confirmado lo arma
# Assistant::AgentDemoRunner.
module Assistant::AgentDemoTools
  AGENT_DEMO_PROPOSAL_TOOLS = %w[propose_agent_demo_link].freeze

  def prepare_agent_demo_link(args)
    raise ArgumentError, 'Solo un Administrador puede compartir la prueba de un agente.' unless @grant.admin?

    agent = demo_agent(args)
    days = args['days'].to_i
    raise ArgumentError, '¿Por cuántos días? Dime de 1 a 365.' unless days.between?(1, AgentDemoLink::MAX_DAYS)

    [{ 'agent_id' => agent.id, 'days' => days, 'name' => args['name'].to_s.strip.first(80) },
     { 'target' => agent.name, 'rows' => [['AGENT', agent.name], ['DAYS', days.to_s], ['NAME', args['name'].presence || '—']] }]
  end

  def demo_agent(args)
    scope = @account.tracking_templates.where(engine: Motor2::ENGINE, archived_at: nil)
    agent = scope.find_by(id: args['agent_id']) if args['agent_id'].present?
    if agent.nil? && args['agent_name'].present?
      agent = scope.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(args['agent_name'].to_s.strip)}%").first
    end
    agent || raise(ArgumentError, 'No encontré ese agente. Solo se comparten agentes del Motor 2.0 (Agentes listos y agentes 2.0).')
  end
end
