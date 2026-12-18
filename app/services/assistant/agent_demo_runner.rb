# frozen_string_literal: true

# Asistente (Dali) — la liga de prueba confirmada (AgentDemos::Links). Se incluye en Assistant::Executor.
module Assistant::AgentDemoRunner
  def run_agent_demo_link(payload)
    raise Assistant::Executor::Refused, 'Solo un Administrador puede compartir la prueba de un agente.' unless @grant.admin?

    agent = @account.tracking_templates.where(engine: Motor2::ENGINE).find(payload['agent_id'])
    link = AgentDemos::Links.create!(agent, user: @user, days: payload['days'], name: payload['name'])
    label = "Liga de prueba de #{agent.name} (vence el #{I18n.l(link.expires_at.to_date)}): #{link.url}"
    done(label, "#{base}/inbox/#{AgentDemos::Inbox.id_for(@account)}")
  rescue ActiveRecord::RecordInvalid => e
    raise Assistant::Executor::Refused, e.record.errors.full_messages.to_sentence
  end
end
