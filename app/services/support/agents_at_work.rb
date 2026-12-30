# Qué agentes IA están trabajando de verdad. A «¿qué agentes tengo en ejecución?» Dali contestó «33»: eran todos los que existen, porque la
# lista no decía si trabajan (revisión de pláticas reales, 30/12/2026). Solo lee.
#   work = Support::AgentsAtWork.new(account, agents, inboxes: las que ve la persona)
#   work.of(agent) → { trabaja:, atiende:, conversaciones_en_curso:, campanas_en_curso: } (lo que no aplica no viene)
#   work.ids       → los que trabajan
# Trabaja: atiende una bandeja, lleva conversaciones en curso o lo usa una campaña en curso. No cuentan las pláticas del Probador.
class Support::AgentsAtWork
  MAX_INBOXES = 5
  NOT_CLIENTS = 'Channel::Internal'.freeze

  def initialize(account, agents, inboxes:)
    @account = account
    @agents = agents
    @visible = inboxes
  end

  def ids = @ids ||= (attending.keys | talks.keys | campaigns.keys)

  def of(agent)
    { trabaja: ids.include?(agent.id) ? 'sí' : 'no', atiende: attended(agent), conversaciones_en_curso: talks[agent.id],
      campanas_en_curso: campaigns[agent.id] }.compact
  end

  private

  # Las bandejas que la persona no ve se cuentan, sin nombrarlas.
  def attended(agent)
    found = attending[agent.id] or return
    seen, hidden = found.partition { |inbox, _how| visible_ids.include?(inbox.id) }
    shown = seen.first(MAX_INBOXES).map { |inbox, how| "«#{inbox.name}» (#{how})" }
    more = seen.size - shown.size
    shown << "y #{more} más" if more.positive?
    shown << "#{hidden.size} que esta persona no ve" if hidden.any?
    shown
  end

  def visible_ids = @visible_ids ||= @visible.reorder(nil).pluck(:id).to_set

  # { id del agente => [[bandeja, cómo], …] }
  def attending
    @attending ||= pairs.group_by(&:first).slice(*known).transform_values { |list| list.map(&:last).uniq(&:first) }
  end

  def pairs
    attendance = Support::AiAttendance.new(@account)
    client_inboxes.flat_map { |inbox| attendance.agents_for(inbox).map { |agent, how| [agent.id, [inbox, how]] } }
  end

  def client_inboxes
    @account.inboxes.where.not(channel_type: NOT_CLIENTS).where.not(id: tester_inboxes).order(:name)
  end

  def tester_inboxes
    marked = Channel::Api.where(account_id: @account.id).where("additional_attributes ->> :mark = 'true'", mark: AgentTester::Sandbox::MARK)
    Inbox.where(account_id: @account.id, channel_type: 'Channel::Api', channel_id: marked.select(:id)).select(:id)
  end

  def talks
    @talks ||= begin
      tests = AgentTester::Sandbox.new(@account).conversations.select(:id)
      ContactTracking.active_or_scheduled.where(account_id: @account.id, tracking_template_id: known)
                     .where('conversation_id IS NULL OR conversation_id NOT IN (?)', tests).group(:tracking_template_id).count
    end
  end

  def campaigns
    @campaigns ||= @account.tracking_campaigns.real.where(status: 'running', tracking_template_id: known).group(:tracking_template_id).count
  end

  def known = @known ||= @agents.reorder(nil).pluck(:id)
end
