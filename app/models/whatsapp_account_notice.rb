# frozen_string_literal: true

# == Schema Information
#
# Table name: whatsapp_account_notices
#
#  id           :bigint           not null, primary key
#  details      :jsonb            not null
#  event        :string
#  field        :string           not null
#  occurred_at  :datetime         not null
#  phone_number :string
#  created_at   :datetime         not null
#  waba_id      :string           not null
#
# Indexes
#
#  index_whatsapp_account_notices_on_waba_id_and_occurred_at  (waba_id,occurred_at)
#

# W2 (docs/dali_terceros_y_correo_plan.md §8): qué avisó Meta de una cuenta de WhatsApp y cuándo, para que Dali conteste por lo que pasó y no solo
# por cómo está ahora. Son de la cuenta de WhatsApp (waba_id), no de una empresa del sistema. Se guardan RETENTION (T-D19).
# ⚠️ Hay que activar cada aviso (FIELDS) en la app de Meta: WhatsApp › Configuration › Webhooks.
class WhatsappAccountNotice < ApplicationRecord
  RETENTION = 90.days
  # aviso → los datos que se guardan (ninguno es de un cliente)
  FIELDS = {
    'account_update' => %w[ban_info restriction_info violation_info disconnection_info],
    'phone_number_quality_update' => %w[old_limit current_limit max_daily_conversations_per_business],
    'phone_number_name_update' => %w[requested_verified_name rejection_reason],
    'business_capability_update' => %w[max_daily_conversations_per_business max_daily_conversation_per_phone],
    'account_review_update' => [],
    'template_category_update' => %w[message_template_name message_template_language previous_category correct_category new_category]
  }.freeze

  validates :waba_id, :occurred_at, presence: true
  validates :field, inclusion: { in: FIELDS.keys }

  # change: { field:, value: } de un webhook de Meta. Meta lo repite si no le contestamos a tiempo: el mismo no se guarda dos veces.
  def self.store!(waba_id, change, time)
    value = change[:value].to_h.with_indifferent_access
    at = time.to_i.positive? ? Time.zone.at(time.to_i) : Time.current
    find_or_create_by!(waba_id: waba_id.to_s, field: change[:field], occurred_at: at, event: (value[:event] || value[:decision]).to_s.presence,
                       phone_number: (value[:phone_number] || value[:display_phone_number]).to_s.gsub(/\D/, '').presence,
                       details: value.slice(*FIELDS.fetch(change[:field])).to_h)
  end
end
