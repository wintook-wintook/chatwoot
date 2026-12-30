# A2 (docs/dali_terceros_y_correo_plan.md §7): las pláticas del Probador que alcanza a ver la persona, con los permisos del Probador:
# quien cambia agentes, todas; quien solo prueba, las suyas y sin la causa (Support::Checks::AgentTurn).
module Support::TesterTalks
  module_function

  def find(account:, user:, grant:, number:)
    scope = AgentTester::Sandbox.new(account).conversations
    scope = scope.where("conversations.additional_attributes ->> 'agent_tester_user_id' = ?", user.id.to_s) unless grant.writable?('ai_agents')
    scope.find_by(display_id: number)
  end

  def tester?(conversation) = conversation.additional_attributes.to_h[AgentTester::Sandbox::MARK].to_s == 'true'
end
