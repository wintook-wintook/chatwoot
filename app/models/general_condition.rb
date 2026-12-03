# == Schema Information
#
# Table name: general_conditions
#
#  id         :bigint           not null, primary key
#  active     :boolean          default(TRUE), not null
#  body       :text             not null
#  title      :string(100)      not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#
# Indexes
#
#  index_general_conditions_on_account_and_title  (account_id, lower((title)::text)) UNIQUE
#  index_general_conditions_on_account_id         (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
# Catálogos › Condiciones generales — un bloque de texto de condiciones («Garantía», «Entrega e instalación»…) que
# se elige en la cotización (una por cotización). El título solo sirve para identificarla; se imprime el contenido,
# con sus variables ({{cliente}}, {{condicion_pago}}…: Quotes::Document::VARIABLES) llenas con los datos de la
# cotización. La cotización guarda una copia del contenido: lo ya enviado no cambia si después se edita; los
# borradores sí toman el contenido nuevo. Una que ya se usa no se borra: se desactiva.
class GeneralCondition < ApplicationRecord
  BODY_MAX = 20_000

  belongs_to :account
  has_many :quotes, dependent: :nullify

  before_validation :normalize
  validates :title, presence: true, length: { maximum: 100 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :body, presence: true, length: { maximum: BODY_MAX }
  after_update :refresh_drafts, if: :saved_change_to_body?

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(Arel.sql('LOWER(title)')) }

  def in_use? = quotes.exists?

  private

  def normalize
    self.title = title.to_s.squish
    self.body = body.to_s.gsub("\r\n", "\n").strip
  end

  def refresh_drafts
    quotes.draft.update_all(general_condition_text: body, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
