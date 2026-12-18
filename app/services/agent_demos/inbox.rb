# frozen_string_literal: true

# Liga de prueba de un agente — la bandeja «Pruebas de agentes» (canal API sin webhook: no manda nada a ningún lado).
# Se crea sola con la primera liga; su id queda en la cuenta. Quien crea una liga queda como miembro para verla.
module AgentDemos::Inbox
  KEY = 'agent_demo_inbox_id'
  LABEL = 'prueba-de-agente'

  module_function

  def for(account, user: nil)
    inbox = find(account) || create!(account)
    InboxMember.find_or_create_by!(inbox: inbox, user: user) if user && account.account_users.exists?(user_id: user.id)
    inbox
  end

  def find(account)
    id = account.custom_attributes.to_h[KEY]
    id && account.inboxes.find_by(id: id)
  end

  def id_for(account) = account.custom_attributes.to_h[KEY]

  def create!(account)
    account.with_lock do
      existing = find(account.reload)
      next existing if existing

      channel = Channel::Api.create!(account: account)
      name = I18n.with_locale(account.locale.presence || I18n.default_locale) { I18n.t('agent_demos.inbox_name') }
      inbox = account.inboxes.create!(name: name, channel: channel, enable_auto_assignment: false)
      account.update_columns(custom_attributes: account.custom_attributes.to_h.merge(KEY => inbox.id)) # rubocop:disable Rails/SkipsModelValidations
      inbox
    end
  end
end
