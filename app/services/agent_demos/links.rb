# frozen_string_literal: true

# Liga de prueba de un agente — crear, alargar y apagar (pantalla del agente y Dali).
#   AgentDemos::Links.create!(template, user:, days:, name:, max_messages:)
#   AgentDemos::Links.update!(link, days:, active:)
module AgentDemos::Links
  DEFAULT_DAYS = 7

  module_function

  def create!(template, user:, days: DEFAULT_DAYS, name: nil, max_messages: nil)
    link = AgentDemoLink.new(account: template.account, tracking_template: template, created_by: user,
                             name: name.to_s.strip.presence || default_name(template),
                             expires_at: expires(days))
    link.max_messages = max_messages.to_i if max_messages.present?
    link.save!
    AgentDemos::Inbox.for(template.account, user: user)
    link
  end

  def update!(link, days: nil, active: nil)
    link.expires_at = expires(days) if days.present?
    link.active = ActiveModel::Type::Boolean.new.cast(active) unless active.nil?
    link.save!
    link
  end

  def default_name(template)
    I18n.with_locale(template.account.locale.presence || I18n.default_locale) do
      I18n.t('agent_demos.default_name', agent: template.name).first(80)
    end
  end

  # Los días cuentan desde hoy, hasta el final de ese día.
  def expires(days)
    days = days.to_i
    raise ArgumentError, I18n.t('agent_demos.errors.days', max: AgentDemoLink::MAX_DAYS) unless days.between?(1, AgentDemoLink::MAX_DAYS)

    (Time.current + days.days).end_of_day
  end

  def json(link)
    { id: link.id, name: link.name, url: link.url, agent_id: link.tracking_template_id, agent_name: link.tracking_template&.name,
      expires_at: link.expires_at, expired: link.expired?, active: link.active, usable: link.usable?,
      max_messages: link.max_messages, opens: link.opens_count, chats: link.chats_count,
      created_by: link.created_by&.available_name, created_at: link.created_at }
  end
end
