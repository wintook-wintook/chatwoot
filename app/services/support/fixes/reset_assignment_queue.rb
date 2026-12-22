# A4 (docs/agente_soporte_plan.md §10.2): reacomodar la lista de turnos del reparto automático de una bandeja cuando no
# coincide con sus colaboradores (F7). Solo el Administrador; no cambia quién está en la bandeja.
class Support::Fixes::ResetAssignmentQueue < Support::Fixes::Base
  def allowed? = grant.admin? && inbox.present?
  def needed? = inbox.enable_auto_assignment? && members.any? && members != queue
  def done = "Listo: el reparto de «#{inbox.name}» quedó con sus #{members.size} colaboradores."

  def preview
    { what: "Reacomodar el reparto automático de «#{inbox.name}»", change: "Turnos desacomodados → sus #{members.size} colaboradores",
      reversible: false }
  end

  def apply!
    before = queue
    AutoAssignment::InboxRoundRobinService.new(inbox: inbox).reset_queue
    { before: { 'queue' => before }, after: { 'queue' => queue } }
  end

  private

  def inbox = @inbox ||= account.inboxes.find_by(id: params['inbox_id'])
  def members = InboxMember.where(inbox_id: inbox.id).pluck(:user_id).sort
  def queue = Redis::Alfred.lrange(format(Redis::Alfred::ROUND_ROBIN_AGENTS, inbox_id: inbox.id)).map(&:to_i).sort
end
