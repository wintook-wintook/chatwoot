# == Schema Information
#
# Table name: equipment_receptions
#
#  id                :bigint           not null, primary key
#  answers           :jsonb            not null
#  meter_value       :decimal(12, 1)
#  promised_at       :datetime
#  reported_fault    :text
#  signature         :text
#  signed_by         :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  case_ticket_id    :bigint           not null
#  customer_asset_id :bigint
#  user_id           :bigint
#
# Indexes
#
#  index_equipment_receptions_on_account_id         (account_id)
#  index_equipment_receptions_on_case_ticket_id     (case_ticket_id) UNIQUE
#  index_equipment_receptions_on_customer_asset_id  (customer_asset_id)
#  index_equipment_receptions_on_user_id            (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (case_ticket_id => case_tickets.id) ON DELETE => cascade
#  fk_rails_...  (customer_asset_id => customer_assets.id) ON DELETE => nullify
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# Plan-Servicio-Taller-Equipos T2 — la hoja de recepción de una orden de taller (Workshop::Reception): las respuestas
# de lo que se revisa según el tipo de equipo, la lectura del medidor, la falla con las palabras del cliente, la fecha
# promesa, la firma del cliente y las fotos. Una por orden; se ve en la orden y en el portal del cliente.
class EquipmentReception < ApplicationRecord
  MAX_PHOTOS = 12

  belongs_to :account
  belongs_to :case_ticket
  belongs_to :customer_asset, optional: true
  belongs_to :user, optional: true
  has_many_attached :photos

  validates :case_ticket_id, uniqueness: true
  validates :reported_fault, length: { maximum: 4000 }
  validate :photos_limit

  # Para la orden y el portal: cada punto de la hoja con su respuesta.
  def sheet
    items = customer_asset&.equipment_type&.intake_items || []
    items.map { |item| item.merge('answer' => answers.to_h[item['key']]) }
  end

  private

  def photos_limit
    errors.add(:photos, "máximo #{MAX_PHOTOS}") if photos.attachments.size > MAX_PHOTOS
  end
end
