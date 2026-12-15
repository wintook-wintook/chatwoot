# frozen_string_literal: true

# == Schema Information
#
# Table name: client_files
#
#  id                    :bigint           not null, primary key
#  byte_size             :bigint
#  checksum              :string
#  direction             :string           default("team"), not null
#  external_url          :string(2048)
#  hidden_at             :datetime
#  mime_type             :string
#  name                  :string           not null
#  occurred_at           :datetime         not null
#  source                :string           not null
#  storage               :string           default("local"), not null
#  visible_to_client     :boolean          default(FALSE), not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :bigint           not null
#  blob_id               :bigint
#  case_ticket_id        :bigint
#  category_id           :bigint
#  contact_id            :bigint
#  conversation_id       :bigint
#  external_id           :string
#  organization_id       :bigint
#  sender_contact_id     :bigint
#  storage_attachment_id :bigint
#  user_id               :bigint
#
# Indexes
#
#  index_client_files_on_account_id_and_case_ticket_id   (account_id,case_ticket_id)
#  index_client_files_on_account_id_and_checksum         (account_id,checksum)
#  index_client_files_on_account_id_and_contact_id       (account_id,contact_id)
#  index_client_files_on_account_id_and_conversation_id  (account_id,conversation_id)
#  index_client_files_on_account_id_and_organization_id  (account_id,organization_id)
#  index_client_files_on_storage_attachment_id           (storage_attachment_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (blob_id => active_storage_blobs.id) ON DELETE => cascade
#  fk_rails_...  (case_ticket_id => case_tickets.id) ON DELETE => nullify
#  fk_rails_...  (category_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => nullify
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => nullify
#  fk_rails_...  (organization_id => organizations.id) ON DELETE => nullify
#  fk_rails_...  (sender_contact_id => contacts.id) ON DELETE => nullify
#  fk_rails_...  (storage_attachment_id => active_storage_attachments.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
class ClientFile < ApplicationRecord
  SOURCES = %w[upload portal_upload portal_task conversation work_log task_report payment deadline link].freeze
  DIRECTIONS = %w[client team].freeze
  STORAGES = %w[local drive link].freeze
  OWN_FILE_SOURCES = %w[upload portal_upload].freeze
  TEAM_ADDED_SOURCES = %w[upload link].freeze # se borran de verdad (quien lo agregó o el Administrador)
  MAX_FILE_SIZE = UploadRules.max_bytes(:document) # 10 MB (reglas de archivos 2026-12-11)

  belongs_to :account
  belongs_to :organization, optional: true
  belongs_to :contact, optional: true
  belongs_to :case_ticket, optional: true
  belongs_to :conversation, optional: true
  belongs_to :storage_attachment, class_name: 'ActiveStorage::Attachment', optional: true
  belongs_to :blob, class_name: 'ActiveStorage::Blob', optional: true
  belongs_to :category, class_name: 'CrmLookup', optional: true
  belongs_to :user, optional: true
  belongs_to :sender_contact, class_name: 'Contact', optional: true

  has_one_attached :file # upload / portal_upload de antes de Drive (2026-12-10)

  validates :source, inclusion: { in: SOURCES }
  validates :direction, inclusion: { in: DIRECTIONS }
  validates :name, presence: true, length: { maximum: 255 }
  validates :storage, inclusion: { in: STORAGES }
  validates :blob, presence: true, if: -> { storage == 'local' }
  validates :external_url, presence: true, format: { with: %r{\Ahttps?://}i }, length: { maximum: 2048 }, if: :external?
  validate :belongs_to_a_client
  validate :category_of_account

  scope :shown, -> { where(hidden_at: nil) }
  scope :recent_first, -> { order(occurred_at: :desc, id: :desc) }
  # Lo que el cliente ve en «Mis documentos»: lo suyo y lo que le compartimos.
  scope :for_portal, -> { shown.where(visible_to_client: true).or(shown.where(direction: 'client')) }

  def own_file? = OWN_FILE_SOURCES.include?(source)
  def external? = storage != 'local'
  def drive? = storage == 'drive'
  def team_added? = TEAM_ADDED_SOURCES.include?(source)

  private

  def belongs_to_a_client
    return if case_ticket_id || contact_id || organization_id

    errors.add(:base, 'el archivo debe ser de un caso, un contacto o una organización')
  end

  def category_of_account
    return if category.nil? || (category.account_id == account_id && category.file_category?)

    errors.add(:category, 'no es una categoría del expediente')
  end
end
