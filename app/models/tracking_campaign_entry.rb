# frozen_string_literal: true

# == Schema Information
#
# Table name: tracking_campaign_entries
#
#  id                   :bigint           not null, primary key
#  reason               :string
#  source               :string           not null
#  status               :string           not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  automation_rule_id   :bigint
#  contact_id           :bigint           not null
#  contact_tracking_id  :bigint
#  conversation_id      :bigint
#  tracking_campaign_id :bigint           not null
#
# Indexes
#
#  index_tracking_campaign_entries_by_status                (tracking_campaign_id,status)
#  index_tracking_campaign_entries_on_account_id            (account_id)
#  index_tracking_campaign_entries_on_automation_rule_id    (automation_rule_id)
#  index_tracking_campaign_entries_on_contact_id            (contact_id)
#  index_tracking_campaign_entries_on_contact_tracking_id   (contact_tracking_id)
#  index_tracking_campaign_entries_on_conversation_id       (conversation_id)
#  index_tracking_campaign_entries_on_tracking_campaign_id  (tracking_campaign_id)
#  index_tracking_campaign_entries_one_enrollment           (tracking_campaign_id,contact_id) UNIQUE WHERE ((status)::text = 'enrolled'::text)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (automation_rule_id => automation_rules.id) ON DELETE => nullify
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => cascade
#  fk_rails_...  (contact_tracking_id => contact_trackings.id) ON DELETE => nullify
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => nullify
#  fk_rails_...  (tracking_campaign_id => tracking_campaigns.id) ON DELETE => cascade
#
class TrackingCampaignEntry < ApplicationRecord
  SOURCES = %w[batch automation missed_call event renew].freeze # missed_call: diag/llamadas_whatsapp (F8); event: Plan-Eventos E3; renew: Recordar
  STATUSES = %w[enrolled skipped].freeze
  # invalid_email: prospeccion V7a · recently_contacted: Campaña con IA (otra 2.0 le escribió hace poco)
  # excluded_label: Campaña con IA (tiene la etiqueta «no…» de ese tipo de campaña)
  REASONS = %w[campaign_closed already_enrolled active_tracking not_contactable outside_window daily_cap opted_out
               invalid_email recently_contacted excluded_label internal_use].freeze

  belongs_to :account
  belongs_to :tracking_campaign
  belongs_to :contact
  belongs_to :conversation, optional: true
  belongs_to :automation_rule, optional: true
  belongs_to :contact_tracking, optional: true

  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }
  validates :reason, inclusion: { in: REASONS }, if: :skipped?
  validates :reason, absence: true, if: :enrolled?

  scope :enrolled, -> { where(status: 'enrolled') }
  scope :skipped, -> { where(status: 'skipped') }

  def enrolled?
    status == 'enrolled'
  end

  def skipped?
    status == 'skipped'
  end
end
