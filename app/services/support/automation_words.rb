# Agente de soporte · F13: una automatización en palabras y cuál de sus condiciones no se cumple.
#   words.condition(hash)              → «Bandeja igual a Ventas»
#   words.action(hash)                 → «Agregar una etiqueta»
#   words.failing(rule, conversation)  → las condiciones que HOY no se cumplen en esa conversación (cada una sola);
#                                        las de «cambió» no se pueden repetir después (dependen del momento)
class Support::AutomationWords
  CONFIG = Rails.root.join('config/support/automations.yml')
  CHANGED = 'attribute_changed'.freeze

  # Una condición sola, sin volver a validar la regla (ya se validó completa; validar marca errores en Redis).
  class OneCondition < AutomationRules::ConditionsFilterService
    def rule_valid? = true
  end

  def self.config = @config ||= YAML.safe_load(CONFIG.read).freeze

  def initialize(account)
    @account = account
  end

  def event(name) = config.dig('events', name.to_s) || name.to_s
  def action(hash) = config.dig('actions', hash['action_name'].to_s) || hash['action_name'].to_s
  def where(rule) = format(config['where'], rule: rule.name)

  def condition(hash)
    key = hash['attribute_key'].to_s
    [config.dig('attributes', key) || key.humanize, config.dig('operators', hash['filter_operator'].to_s) || hash['filter_operator'],
     values(key, Array(hash['values']))].compact_blank.join(' ')
  end

  def failing(rule, conversation)
    message = conversation.messages.incoming.order(:created_at).last
    rule.conditions.reject { |hash| hash['filter_operator'] == CHANGED }.reject do |hash|
      one = AutomationRule.new(account: @account, event_name: rule.event_name, conditions: [hash.merge('query_operator' => nil)], actions: [])
      OneCondition.new(one, conversation, { message: message }).perform
    end
  end

  private

  def config = self.class.config

  NAMED = { 'inbox_id' => :inboxes, 'team_id' => :teams, 'assignee_id' => :users }.freeze

  # Ids a nombres donde se puede (bandeja, equipo, agente) y el estado como se ve en pantalla; lo demás tal cual.
  def values(key, raw)
    list = raw.map { |value| plain(value) }
    return list.map { |value| status(value) }.join(', ') if key == 'status'

    names = NAMED[key] && @account.public_send(NAMED[key]).where(id: list).pluck(:name)
    (names.presence || list).join(', ')
  end

  def plain(value) = value.is_a?(Hash) ? (value['name'] || value['id']) : value
  def status(value) = config.dig('statuses', value.to_s) || value
end
