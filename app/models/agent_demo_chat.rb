# frozen_string_literal: true

# == Schema Information
#
# Table name: agent_demo_chats
#
#  id                 :bigint           not null, primary key
#  ip_digest          :string
#  messages_count     :integer          default(0), not null
#  state              :jsonb            not null
#  token              :string           not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  account_id         :bigint           not null
#  agent_demo_link_id :bigint           not null
#  contact_id         :bigint
#  conversation_id    :bigint
#
# Indexes
#
#  index_agent_demo_chats_on_account_id          (account_id)
#  index_agent_demo_chats_on_agent_demo_link_id  (agent_demo_link_id)
#  index_agent_demo_chats_on_contact_id          (contact_id)
#  index_agent_demo_chats_on_conversation_id     (conversation_id)
#  index_agent_demo_chats_on_token               (token) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (agent_demo_link_id => agent_demo_links.id) ON DELETE => cascade
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => nullify
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => nullify
#

# Una plática de un prospecto en una liga de prueba (AgentDemoLink). La plática se guarda como conversación en la bandeja
# «Pruebas de agentes»; aquí va la memoria del agente (state) y cuántos mensajes lleva.
class AgentDemoChat < ApplicationRecord
  belongs_to :account
  belongs_to :link, class_name: 'AgentDemoLink', foreign_key: :agent_demo_link_id, inverse_of: :chats, counter_cache: :chats_count
  belongs_to :conversation, optional: true
  belongs_to :contact, optional: true

  has_secure_token :token, length: 32
end
