# frozen_string_literal: true

# Plan-Constructor-CRM — «Tus siguientes 3 pasos» después de construir: lo que falta para que su Kontrolya ya le sirva
# (no solo quede armado). Cada paso se marca solo cuando ya está.
#
#   CrmBuilder::NextSteps.new(account).call
#   → [{ 'key' => 'agent', 'done' => false, 'page' => 'ready_agents', 'path' => 'tracking-dashboard/ready-agents' }, …]
class CrmBuilder::NextSteps
  def initialize(account)
    @account = account
  end

  def call
    [step('agent', agent_on?, 'ready_agents'), step('team', @account.users.count > 1, 'users'),
     step('clients', @account.contacts.exists?, 'contacts')]
  end

  private

  # Un agente del Motor 2.0 ya atiende (tiene su WhatsApp y está prendido).
  def agent_on? = @account.tracking_templates.exists?(engine: Motor2::ENGINE, attending: true)

  def step(key, done, page)
    { 'key' => key, 'done' => done, 'page' => page, 'path' => Assistant::Pages::SCREENS.dig(page, 'path') }
  end
end
