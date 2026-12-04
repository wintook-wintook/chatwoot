# frozen_string_literal: true

# == Schema Information
#
# Table name: crm_characteristic_values
#
#  id                :bigint           not null, primary key
#  code              :string(3)
#  erp_synced_at     :datetime
#  name              :string(20)       not null
#  position          :integer          default(0), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  characteristic_id :bigint           not null
#  erp_id            :string
#
# Indexes
#
#  index_crm_characteristic_values_on_erp_id    (characteristic_id,erp_id) UNIQUE WHERE (erp_id IS NOT NULL)
#  index_crm_characteristic_values_unique_code  (characteristic_id, lower((code)::text)) UNIQUE WHERE (code IS NOT NULL)
#  index_crm_characteristic_values_unique_name  (characteristic_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (characteristic_id => crm_characteristics.id) ON DELETE => cascade
#
class CrmCharacteristicValue < ApplicationRecord
  belongs_to :characteristic, class_name: 'CrmCharacteristic', inverse_of: :values

  before_validation do
    self.name = name.to_s.squish
    self.code = code.to_s.strip.presence
  end

  validates :name, presence: true, length: { maximum: 20 }
  validates :code, length: { maximum: 3 }
  validates :erp_id, uniqueness: { scope: :characteristic_id }, allow_nil: true
end
