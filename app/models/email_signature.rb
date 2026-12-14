# frozen_string_literal: true

# == Schema Information
#
# Table name: email_signatures
#
#  id            :bigint           not null, primary key
#  color         :string           default("#1f5fbf"), not null
#  data          :jsonb            not null
#  layout        :string           default("left"), not null
#  name          :string           not null
#  principal     :boolean          default(FALSE), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  account_id    :bigint           not null
#  created_by_id :bigint
#
# Indexes
#
#  index_email_signatures_on_account_and_name  (account_id, lower((name)::text)) UNIQUE
#  index_email_signatures_on_account_id        (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#
# Catálogos › Firmas de correo: las firmas de la empresa, con imagen y texto, para escogerlas en las campañas por correo
# (brief['signature_id']). Se arman con campos, no con un editor libre: así se ven bien en Gmail, Outlook y celular. El HTML
# lo hace EmailSignatures::Html.
#   layout     left (imagen a la izquierda) · top (arriba) · text (solo texto) · image (la firma completa es una imagen)
#   data       { person, role, company, phone, whatsapp, email, website, address, final_text, image_link, banner_link,
#                use_logo (el logo de la empresa), facebook, instagram, linkedin, tiktok, youtube }
#   principal  la que traen las campañas nuevas (una por cuenta)
class EmailSignature < ApplicationRecord
  LAYOUTS = %w[left top text image].freeze
  SOCIALS = %w[facebook instagram linkedin tiktok youtube].freeze
  LINKS = (%w[website image_link banner_link] + SOCIALS).freeze
  TEXTS = { 'person' => 100, 'role' => 100, 'company' => 120, 'phone' => 40, 'whatsapp' => 40, 'email' => 120, 'address' => 200,
            'final_text' => 1000 }.freeze
  IMAGE_TYPES = %w[image/jpeg image/png image/gif].freeze
  MAX_BYTES = 2.megabytes
  MAX = 50

  belongs_to :account
  belongs_to :created_by, class_name: 'User', optional: true
  has_one_attached :image
  has_one_attached :banner

  before_validation :clean
  after_destroy :promote_another, if: :principal?
  after_save :only_one_principal, if: -> { principal? && saved_change_to_principal? }

  validates :name, presence: true, length: { maximum: 80 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :layout, inclusion: { in: LAYOUTS }
  validates :color, format: { with: /\A#\h{6}\z/ }
  validate :image_files
  validate :under_limit, on: :create

  scope :ordered, -> { order(principal: :desc, name: :asc) }

  # Las campañas sin terminar que la llevan.
  def campaigns
    account.tracking_campaigns.real.where(engine: '2').where("brief ->> 'signature_id' = ?", id.to_s).where.not(status: 'finished')
  end

  # El logo de la empresa si así lo eligió y no subió otra imagen.
  def picture
    return image if image.attached?

    account.brand_logo if data['use_logo'] && account.brand_logo.attached?
  end

  private

  def clean
    self.name = name.to_s.squish
    self.principal = true if new_record? && !account&.email_signatures&.exists?
    self.data = clean_data(data.to_h.stringify_keys).compact_blank
  end

  def clean_data(raw)
    texts = TEXTS.to_h { |key, max| [key, (key == 'final_text' ? raw[key].to_s.strip : raw[key].to_s.squish).first(max)] }
    texts.merge(LINKS.index_with { |key| link(raw[key]) }).merge('use_logo' => ActiveModel::Type::Boolean.new.cast(raw['use_logo']))
  end

  # «grupo.com» → «https://grupo.com»; lo que no es una dirección de internet no se guarda.
  def link(value)
    text = value.to_s.strip.first(500)
    return if text.blank?

    text = "https://#{text}" unless text.match?(/\A[a-z][a-z0-9+.-]*:/i)
    text if text.match?(%r{\Ahttps?://[^\s"'<>]+\.[^\s"'<>]+\z}i)
  end

  def image_files
    { image: image, banner: banner }.each do |key, file|
      next unless file.attached?

      errors.add(key, 'debe ser JPG, PNG o GIF') if IMAGE_TYPES.exclude?(file.content_type.to_s)
      errors.add(key, 'pesa más de 2 MB') if file.byte_size.to_i > MAX_BYTES
    end
  end

  def under_limit
    errors.add(:base, "Puedes tener hasta #{MAX} firmas.") if account && account.email_signatures.count >= MAX
  end

  def only_one_principal = account.email_signatures.where.not(id: id).where(principal: true).find_each { |other| other.update!(principal: false) }

  def promote_another = account.email_signatures.ordered.first&.update!(principal: true)
end
