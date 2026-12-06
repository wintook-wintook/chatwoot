# == Schema Information
#
# Table name: account_blueprints
#
#  id         :bigint           not null, primary key
#  built_at   :datetime
#  data       :jsonb            not null
#  messages   :jsonb            not null
#  result     :jsonb            not null
#  status     :string           default("draft"), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#  user_id    :bigint
#
# Indexes
#
#  index_account_blueprints_on_account_id_and_status  (account_id,status)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# Plan-Constructor-CRM K1 — el plano de la cuenta («Construye tu Kontrolya con Dali»).
#
#   status    draft (el que Dali va editando; uno por cuenta) · built (ya se construyó) · undone (se deshizo)
#   data      el plano (CrmBuilder::Plan): business, modules, case_types, reasons, task_outcomes, unit_types,
#             equipment_types, agents, working_hours, requests, summary
#   messages  la plática con Dali [{ role, content, at }] (máx. MAX_MESSAGES)
#   result    lo que creó «Construir» (CrmBuilder::Apply), para deshacerlo (CrmBuilder::Undo)
class AccountBlueprint < ApplicationRecord
  STATUSES = %w[draft built undone].freeze
  MAX_MESSAGES = 80

  belongs_to :account
  belongs_to :user, optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :built, -> { where(status: 'built') }

  # El borrador de la cuenta; si no hay, uno nuevo que arranca con lo que la cuenta ya tiene.
  def self.draft_for(account, user)
    where(account_id: account.id, status: 'draft').order(:id).last ||
      create!(account_id: account.id, user: user, data: CrmBuilder::Plan.from_snapshot(CrmBuilder::Snapshot.new(account).call))
  end

  def self.last_built(account) = built.where(account_id: account.id).order(built_at: :desc).first

  def add_message(role, content)
    entry = { 'role' => role.to_s, 'content' => content.to_s.first(4000), 'at' => Time.current.iso8601 }
    update!(messages: (Array(messages) + [entry]).last(MAX_MESSAGES))
    entry
  end
end
