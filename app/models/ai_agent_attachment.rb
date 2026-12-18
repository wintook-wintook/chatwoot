# == Schema Information
#
# Table name: ai_agent_attachments
#
#  id                   :bigint           not null, primary key
#  name                 :string           not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  tracking_template_id :bigint           not null
#
# Indexes
#
#  index_ai_agent_attachments_on_account_id            (account_id)
#  index_ai_agent_attachments_on_template_and_name     (tracking_template_id,name) UNIQUE
#  index_ai_agent_attachments_on_tracking_template_id  (tracking_template_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (tracking_template_id => tracking_templates.id)
#

# Del vendedor (tracking_template) o de una Campaña con Vendedor IA (tracking_campaign: «Imágenes y archivos de esta
# oferta», con su regla en `rules`: { 'about', 'attempts' => [1, 2], 'interest', 'ask', 'confirm' }).
class AiAgentAttachment < ApplicationRecord
  belongs_to :tracking_template, optional: true
  belongs_to :tracking_campaign, optional: true
  belongs_to :account

  # Los de la oferta de una campaña (en «Prueba real», los de la campaña de verdad).
  scope :of_campaign, ->(campaign) { where(tracking_campaign_id: campaign.test_of_id || campaign.id) }

  # Sin los que se subieron desde un correo de la campaña (TrackingCampaigns::EmailFiles): esos van ahí, no en la plática.
  scope :for_talk, -> { where("COALESCE(ai_agent_attachments.rules ->> 'email', '') <> 'true'") }

  has_one_attached :file

  # Slug inequívoco para que el token {{name}} termine sin ambigüedad al parsearse.
  NAME_FORMAT = /\A[a-zA-Z0-9_-]+\z/

  # Un índice único por dueño (agente o campaña): ai_agent_attachments_on_template_and_name / _on_campaign_and_name.
  validates :name, presence: true, length: { minimum: 1, maximum: 60 }
  validates :name, uniqueness: { scope: %i[tracking_template_id tracking_campaign_id], case_sensitive: false } # rubocop:disable Rails/UniqueValidationWithoutIndex
  validate :owner_present
  validate :name_format
  validate :file_must_be_attached
  # Al subirlo y al reemplazarlo («Reemplazar archivo»).
  validate :whatsapp_limits, if: -> { new_record? || attachment_changes['file'].present? }

  # Lo que WhatsApp acepta (los agentes los mandan por ahí): imagen JPG/PNG hasta 5 MB, video o audio
  # hasta 16 MB, documento hasta 100 MB.
  LIMITS_MB = { 'image' => 5, 'video' => 16, 'audio' => 16 }.freeze
  IMAGE_TYPES = %w[image/jpeg image/png].freeze
  DOCUMENT_MB = 100

  private

  def owner_present
    errors.add(:base, 'el archivo es de un agente o de una campaña') if tracking_template.nil? && tracking_campaign.nil?
  end

  def name_format
    return if name.blank? || name.to_s.match?(NAME_FORMAT)

    errors.add(:name, 'solo admite letras, números, guion y guion bajo (sin espacios)')
  end

  def file_must_be_attached
    errors.add(:file, 'debe adjuntarse un archivo') unless file.attached?
  end

  EMAIL_IMAGES = %w[image/jpeg image/png image/gif].freeze

  # El que va en un correo: lo que cabe en un correo y se ve en cualquier programa.
  def email_limits
    type = file.content_type.to_s
    errors.add(:file, 'la imagen debe ser JPG, PNG o GIF') if type.start_with?('image/') && EMAIL_IMAGES.exclude?(type)
    errors.add(:file, 'pesa más de 10 MB (lo más que lleva un correo)') if file.byte_size.to_i > TrackingCampaigns::EmailFiles::MAX_BYTES
  end

  def whatsapp_limits
    return unless file.attached?
    return email_limits if rules.to_h['email']

    type = file.content_type.to_s
    errors.add(:file, 'la imagen debe ser JPG o PNG (WhatsApp no manda otras)') if type.start_with?('image/') && IMAGE_TYPES.exclude?(type)
    limit = LIMITS_MB[type.split('/').first] || DOCUMENT_MB
    errors.add(:file, "pesa más de #{limit} MB (lo más que acepta WhatsApp)") if file.byte_size.to_i > limit.megabytes
  end
end
