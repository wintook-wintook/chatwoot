# frozen_string_literal: true

# == Schema Information
#
# Table name: agent_demo_links
#
#  id                   :bigint           not null, primary key
#  active               :boolean          default(TRUE), not null
#  chats_count          :integer          default(0), not null
#  daily_chats          :integer          default(30), not null
#  expires_at           :datetime         not null
#  max_messages         :integer          default(40), not null
#  name                 :string           not null
#  opens_count          :integer          default(0), not null
#  token                :string           not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  created_by_id        :bigint
#  tracking_template_id :bigint           not null
#
# Indexes
#
#  index_agent_demo_links_on_account_id            (account_id)
#  index_agent_demo_links_on_created_by_id         (created_by_id)
#  index_agent_demo_links_on_token                 (token) UNIQUE
#  index_agent_demo_links_on_tracking_template_id  (tracking_template_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (tracking_template_id => tracking_templates.id) ON DELETE => cascade
#

# Liga de prueba de un agente (2026-12-18): una página pública (/prueba/:token) donde un prospecto platica con un agente
# del Motor 2.0 sin WhatsApp ni Telegram. Vence sola (los días se ponen al compartir) y se puede apagar.
class AgentDemoLink < ApplicationRecord
  MAX_DAYS = 365

  belongs_to :account
  belongs_to :tracking_template
  belongs_to :created_by, class_name: 'User', optional: true
  has_many :chats, class_name: 'AgentDemoChat', dependent: :destroy

  has_secure_token :token, length: 24

  validates :name, presence: true, length: { maximum: 80 }
  validates :max_messages, numericality: { only_integer: true, in: 5..200 }
  validates :daily_chats, numericality: { only_integer: true, in: 1..500 }
  validate :motor2_agent

  scope :recent_first, -> { order(created_at: :desc) }

  def expired? = expires_at <= Time.current

  def usable? = active && !expired?

  def url = "#{ENV.fetch('FRONTEND_URL', '')}/prueba/#{token}"

  private

  def motor2_agent
    return if tracking_template && tracking_template.account_id == account_id && Motor2.on?(tracking_template)

    errors.add(:tracking_template, I18n.t('agent_demos.errors.agent'))
  end
end
