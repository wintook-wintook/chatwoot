# frozen_string_literal: true

# == Schema Information
#
# Table name: inboxes
#
#  id                            :integer          not null, primary key
#  allow_agent_to_delete_message :boolean          default(TRUE), not null
#  allow_messages_after_resolved :boolean          default(TRUE)
#  auto_assignment_config        :jsonb
#  business_name                 :string
#  channel_type                  :string
#  csat_response_visible         :boolean          default(FALSE), not null
#  csat_survey_enabled           :boolean          default(FALSE)
#  email_address                 :string
#  enable_auto_assignment        :boolean          default(TRUE)
#  enable_email_collect          :boolean          default(TRUE)
#  external_token                :string
#  greeting_enabled              :boolean          default(FALSE)
#  greeting_message              :string
#  lock_to_single_conversation   :boolean          default(FALSE), not null
#  name                          :string           not null
#  out_of_office_message         :string
#  sender_name_type              :integer          default("friendly"), not null
#  timezone                      :string           default("UTC")
#  working_hours_enabled         :boolean          default(FALSE)
#  created_at                    :datetime         not null
#  updated_at                    :datetime         not null
#  account_id                    :integer          not null
#  channel_id                    :integer          not null
#  portal_id                     :bigint
#
# Indexes
#
#  index_inboxes_on_account_id                   (account_id)
#  index_inboxes_on_channel_id_and_channel_type  (channel_id,channel_type)
#  index_inboxes_on_portal_id                    (portal_id)
#
# Foreign Keys
#
#  fk_rails_...  (portal_id => portals.id)
#

class Inbox < ApplicationRecord
  include Reportable
  include Avatarable
  include OutOfOffisable
  include AccountCacheRevalidator

  # Not allowing characters:
  validates :name, presence: true
  validates :name, if: :check_channel_type?, format: { with: %r{^^\b[^/\\<>@]*\b$}, multiline: true,
                                                       message: I18n.t('errors.inboxes.validations.name') }
  validates :account_id, presence: true
  validates :timezone, inclusion: { in: TZInfo::Timezone.all_identifiers }
  validates :out_of_office_message, length: { maximum: Limits::OUT_OF_OFFICE_MESSAGE_MAX_LENGTH }
  validates :greeting_message, length: { maximum: Limits::GREETING_MESSAGE_MAX_LENGTH }
  validate :ensure_valid_max_assignment_limit

  belongs_to :account
  belongs_to :portal, optional: true

  belongs_to :channel, polymorphic: true, dependent: :destroy

  has_many :campaigns, dependent: :destroy_async
  has_many :contact_inboxes, dependent: :destroy_async
  has_many :contacts, through: :contact_inboxes

  has_many :inbox_members, dependent: :destroy_async
  has_many :members, through: :inbox_members, source: :user
  has_many :conversations, dependent: :destroy_async
  has_many :calls, dependent: :destroy_async # diag/llamadas_whatsapp
  has_many :messages, dependent: :destroy_async

  has_one :agent_bot_inbox, dependent: :destroy_async
  has_one :support_channel_inbox, dependent: :delete # Dali Soporte por canales (C2)
  has_one :agent_bot, through: :agent_bot_inbox
  has_many :webhooks, dependent: :destroy_async
  has_many :hooks, dependent: :destroy_async, class_name: 'Integrations::Hook'
  has_many :contact_trackings, dependent: :destroy
  has_many :command_sessions, dependent: :destroy
  has_many :tracking_templates, dependent: :destroy

  enum sender_name_type: { friendly: 0, professional: 1 }

  after_destroy :delete_round_robin_agents

  after_create_commit :dispatch_create_event
  after_update_commit :dispatch_update_event

  scope :order_by_name, -> { order('lower(name) ASC') }

  def add_member(user_id)
    member = inbox_members.new(user_id: user_id)
    member.save!
  end

  def remove_member(user_id)
    member = inbox_members.find_by!(user_id: user_id)
    member.try(:destroy)
  end

  def facebook?
    channel_type == 'Channel::FacebookPage'
  end

  # Canal nativo de Instagram (Instagram Login), sin Página de Facebook de por medio.
  def native_instagram?
    channel_type == 'Channel::Instagram'
  end

  # Cualquier ruta de Instagram: el canal nativo o la legacy, en la que Instagram viaja
  # dentro de un Channel::FacebookPage con instagram_id. Los consumidores de este método
  # (adjuntos, helpers de mensaje) valen igual para ambas.
  def instagram?
    native_instagram? || (facebook? && channel.instagram_id.present?)
  end

  # feat/chat_interno (plan v2): la bandeja «Interno», donde conversan los agentes.
  def internal?
    channel_type == 'Channel::Internal'
  end

  def tiktok?
    channel_type == 'Channel::Tiktok'
  end

  def web_widget?
    channel_type == 'Channel::WebWidget'
  end

  def api?
    channel_type == 'Channel::Api'
  end

  def email?
    channel_type == 'Channel::Email'
  end

  def twilio?
    channel_type == 'Channel::TwilioSms'
  end

  def twitter?
    channel_type == 'Channel::TwitterProfile'
  end

  def whatsapp?
    channel_type == 'Channel::Whatsapp'
  end

  def assignable_agents
    (account.users.where(id: members.select(:user_id)) + account.administrators).uniq
  end

  def active_bot?
    agent_bot_inbox&.active? || hooks.where(app_id: %w[dialogflow],
                                            status: 'enabled').count.positive? || captain_enabled?
  end

  def captain_enabled?
    captain_hook = account.hooks.where(
      app_id: %w[captain], status: 'enabled'
    ).first

    captain_hook.present? && captain_hook.settings['inbox_ids'].split(',').include?(id.to_s)
  end

  def inbox_type
    channel.name
  end

  def webhook_data
    {
      id: id,
      name: name
    }
  end

  def callback_webhook_url
    case channel_type
    when 'Channel::TwilioSms'
      "#{ENV.fetch('FRONTEND_URL', nil)}/twilio/callback"
    when 'Channel::Sms'
      "#{ENV.fetch('FRONTEND_URL', nil)}/webhooks/sms/#{channel.phone_number.delete_prefix('+')}"
    when 'Channel::Line'
      "#{ENV.fetch('FRONTEND_URL', nil)}/webhooks/line/#{channel.line_channel_id}"
    when 'Channel::Whatsapp'
      "#{ENV.fetch('FRONTEND_URL', nil)}/webhooks/whatsapp/#{channel.phone_number}"
    end
  end

  # Tope por persona (2026-12-08): con «Límite de asignación automática», quien ya tiene ese número de conversaciones
  # abiertas de esta bandeja no entra al reparto por turnos. Estaba solo en enterprise/ (Enterprise::Inbox, que si está
  # cargado hace lo mismo encima): así funciona aunque la parte Enterprise esté apagada (DISABLE_ENTERPRISE).
  # El escalamiento vive en auto_assignment_config['escalation'] (Conversations::Escalation::Settings): guardar el tope u
  # otro ajuste de la asignación desde la pestaña «Agentes» no lo borra.
  def auto_assignment_config=(value)
    kept = (self[:auto_assignment_config] || {}).slice('escalation', 'campaign_rules') # y las reglas de envío de campañas
    super(kept.merge(value.to_h.stringify_keys))
  end

  def member_ids_with_assignment_capacity
    limit = auto_assignment_config.to_h['max_assignment_limit'].to_i
    return members.ids unless limit.positive?

    full = conversations.open.where.not(assignee_id: nil).group(:assignee_id).having('COUNT(*) >= ?', limit).count.keys
    members.ids - full
  end

  private

  def dispatch_create_event
    return if ENV['ENABLE_INBOX_EVENTS'].blank?

    Rails.configuration.dispatcher.dispatch(INBOX_CREATED, Time.zone.now, inbox: self)
  end

  def dispatch_update_event
    return if ENV['ENABLE_INBOX_EVENTS'].blank?

    Rails.configuration.dispatcher.dispatch(INBOX_UPDATED, Time.zone.now, inbox: self, changed_attributes: previous_changes)
  end

  def ensure_valid_max_assignment_limit
    limit = auto_assignment_config.to_h['max_assignment_limit']
    return if limit.blank? || limit.to_i.positive?

    errors.add(:auto_assignment_config, 'el límite de asignación debe ser mayor que 0')
  end

  def delete_round_robin_agents
    ::AutoAssignment::InboxRoundRobinService.new(inbox: self).clear_queue
  end

  def check_channel_type?
    ['Channel::Email', 'Channel::Api', 'Channel::WebWidget'].include?(channel_type)
  end
end

Inbox.prepend_mod_with('Inbox')
Inbox.include_mod_with('Audit::Inbox')
Inbox.include_mod_with('Concerns::Inbox')
