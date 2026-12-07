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
#   status    draft (el que Dali va editando; uno por cuenta) · built (ya se construyó) · undone (se deshizo) ·
#             archived (una plática que se dejó: al regresar después de STALE_AFTER, o con «Empezar otra plática»)
#   data      el plano (CrmBuilder::Plan): business, modules, case_types, reasons, task_outcomes, unit_types,
#             equipment_types, agents, working_hours, requests, summary
#   messages  la plática con Dali [{ role, content, at, ask? }] (máx. MAX_MESSAGES); ask = la pregunta que se le pasó a
#             Dali, el asistente (no es de construir)
#   result    lo que creó «Construir» (CrmBuilder::Apply), para deshacerlo (CrmBuilder::Undo)
class AccountBlueprint < ApplicationRecord
  STATUSES = %w[draft built undone archived].freeze
  MAX_MESSAGES = 80
  STALE_AFTER = 7.days

  belongs_to :account
  belongs_to :user, optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :built, -> { where(status: 'built') }

  # El borrador de la cuenta; si no hay, uno nuevo que arranca con lo que la cuenta ya tiene. Si regresa después de
  # STALE_AFTER sin platicar, la plática vieja se guarda (archived) y empieza otra con la cuenta como está hoy.
  def self.draft_for(account, user)
    draft = where(account_id: account.id, status: 'draft').order(:id).last
    return draft if draft && !draft.stale?

    draft&.archive!
    fresh(account, user)
  end

  def self.fresh(account, user)
    create!(account_id: account.id, user: user, data: CrmBuilder::Plan.from_snapshot(CrmBuilder::Snapshot.new(account).call))
  end

  def stale?
    last = Array(messages).last&.dig('at')
    last.present? && Time.zone.parse(last) < STALE_AFTER.ago
  rescue ArgumentError
    false
  end

  # Se guarda la plática (no se borra) y deja de ser el borrador.
  def archive!
    messages.blank? ? destroy! : update!(status: 'archived')
  end

  def self.last_built(account) = built.where(account_id: account.id).order(built_at: :desc).first

  # extra: p. ej. { 'ask' => '¿cuánto vendí?' } cuando el Constructor le pasa la pregunta a Dali, el asistente.
  def add_message(role, content, extra = {})
    entry = { 'role' => role.to_s, 'content' => content.to_s.first(4000), 'at' => Time.current.iso8601 }.merge(extra.compact)
    update!(messages: (Array(messages) + [entry]).last(MAX_MESSAGES))
    entry
  end
end
