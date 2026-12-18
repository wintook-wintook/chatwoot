# == Schema Information
#
# Table name: attachments
#
#  id               :integer          not null, primary key
#  coordinates_lat  :float            default(0.0)
#  coordinates_long :float            default(0.0)
#  extension        :string
#  external_url     :string
#  fallback_title   :string
#  file_type        :integer          default("image")
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :integer          not null
#  message_id       :integer          not null
#
# Indexes
#
#  index_attachments_on_account_id  (account_id)
#  index_attachments_on_message_id  (message_id)
#

class Attachment < ApplicationRecord
  include Rails.application.routes.url_helpers

  ACCEPTABLE_FILE_TYPES = %w[
    text/csv text/plain text/rtf
    application/json application/pdf
    application/zip application/x-7z-compressed application/vnd.rar application/x-tar
    application/msword application/vnd.ms-excel application/vnd.ms-powerpoint application/rtf
    application/vnd.oasis.opendocument.text
    application/vnd.openxmlformats-officedocument.presentationml.presentation
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
    application/vnd.openxmlformats-officedocument.wordprocessingml.document
  ].freeze
  belongs_to :account
  belongs_to :message
  has_one_attached :file
  # Reglas de archivos (2026-12-11, UploadRules :chat): lo que llega del cliente con un tipo no permitido o de más de
  # 16 MB no se guarda (el mensaje sí entra, con «Archivo no guardado…»); lo que manda una persona del equipo se
  # rechaza con el motivo, igual que si su empresa llegó al límite de almacenamiento (Accounts::StorageUsage).
  before_validation :screen_incoming_file, if: :new_file?
  validate :acceptable_file
  validate :team_file_rules, if: :new_file?
  after_create_commit :count_team_storage
  validates :external_url, length: { maximum: Limits::URL_LENGTH_LIMIT }
  # @tiktok — `embed` es contenido alojado fuera (un vídeo de TikTok compartido en el DM):
  # no hay fichero que guardar, solo la URL. AÑADIR SIEMPRE AL FINAL: el número es lo que
  # se guarda en la base, cambiarlo reinterpretaría los adjuntos existentes.
  enum file_type: { :image => 0, :audio => 1, :video => 2, :file => 3, :location => 4, :fallback => 5, :share => 6, :story_mention => 7,
                    :contact => 8, :ig_reel => 9, :embed => 10 }

  def push_event_data
    return unless file_type
    return base_data.merge(location_metadata) if file_type.to_sym == :location
    return base_data.merge(fallback_data) if file_type.to_sym == :fallback
    return base_data.merge(contact_metadata) if file_type.to_sym == :contact
    return base_data.merge(embed_data) if file_type.to_sym == :embed

    base_data.merge(file_metadata)
  end

  # NOTE: the URl returned does a 301 redirect to the actual file
  def file_url
    file.attached? ? url_for(file) : ''
  end

  # NOTE: for External services use this methods since redirect doesn't work effectively in a lot of cases
  def download_url
    ActiveStorage::Current.url_options = Rails.application.routes.default_url_options if ActiveStorage::Current.url_options.blank?
    file.attached? ? file.blob.url : ''
  end

  def thumb_url
    if file.attached? && file.representable?
      url_for(file.representation(resize_to_fill: [250, nil]))
    else
      ''
    end
  end

  private

  def file_metadata
    metadata = {
      extension: extension,
      data_url: file_url,
      thumb_url: thumb_url,
      file_size: file.byte_size,
      width: file.metadata[:width],
      height: file.metadata[:height]
    }

    metadata[:data_url] = metadata[:thumb_url] = external_url if message.inbox.instagram? && message.incoming?
    metadata
  end

  def location_metadata
    {
      coordinates_lat: coordinates_lat,
      coordinates_long: coordinates_long,
      fallback_title: fallback_title,
      data_url: external_url
    }
  end

  def fallback_data
    {
      fallback_title: fallback_title,
      data_url: external_url
    }
  end

  # @tiktok — sin fichero adjunto: el front lo pinta como enlace al contenido original.
  def embed_data
    { data_url: external_url }
  end

  def base_data
    {
      id: id,
      message_id: message_id,
      file_type: file_type,
      account_id: account_id
    }
  end

  def contact_metadata
    {
      fallback_title: fallback_title
    }
  end

  def should_validate_file?
    return unless file.attached?
    # we are only limiting attachment types in case of website widget
    return unless message.inbox.channel_type == 'Channel::WebWidget'

    true
  end

  def new_file? = attachment_changes['file'].present? && file.attached?

  def team_file? = message.present? && !message.incoming? && message.sender_type == 'User'

  # Tope de la cuenta (Súper Administrador, 2026-12-16) y, en lo que el equipo manda al cliente, el del canal.
  def rule_error
    blob = file.blob
    UploadRules.error_for(name: blob.filename.to_s, content_type: blob.content_type, size: blob.byte_size, context: :chat,
                          account: rule_account, channel: outgoing_channel)
  end

  def rule_account = account || message&.account

  def rule_locale
    locale = rule_account&.locale.to_s
    I18n.available_locales.map(&:to_s).include?(locale) ? locale : I18n.locale
  end

  def outgoing_channel
    return if message.nil? || message.incoming? || message.private?

    UploadRules.channel_kind(message.inbox)
  end

  # Del cliente: si no se puede guardar, queda el aviso en su lugar (fallback) y el archivo no se sube.
  def screen_incoming_file
    return unless message&.incoming?
    return unless rule_error

    self.fallback_title = blocked_file_title(file.blob)
    self.file_type = :fallback
    attachment_changes.delete('file')
    self.file_attachment = nil
  end

  # 2026-12-16: en el idioma de la cuenta (llega en un job, sin idioma de pantalla: salía en inglés).
  def blocked_file_title(blob)
    I18n.with_locale(rule_locale) do
      if blob.byte_size > UploadRules.max_bytes(:chat, rule_account)
        I18n.t('upload_rules.too_big_title', mb: (blob.byte_size.to_f / 1.megabyte).round(1))
      else
        I18n.t('upload_rules.blocked_title', ext: UploadRules.extension(blob.filename.to_s).presence || '?')
      end
    end
  end

  def team_file_rules
    return unless team_file?

    error = rule_error || Accounts::StorageUsage.block_reason(account || message.account, file.blob.byte_size)
    errors.add(:base, error) if error
  end

  def count_team_storage
    return unless team_file? && file.attached?

    Accounts::StorageUsage.new(account).add!(file.blob.byte_size)
  end

  def acceptable_file
    return unless should_validate_file?

    validate_file_size(file.byte_size)
    validate_file_content_type(file.content_type)
  end

  def validate_file_content_type(file_content_type)
    errors.add(:file, 'type not supported') unless media_file?(file_content_type) || ACCEPTABLE_FILE_TYPES.include?(file_content_type)
  end

  def validate_file_size(byte_size)
    # Era 40 MB fijo (de Chatwoot, solo chat web); 2026-12-16: el tope de la cuenta.
    errors.add(:file, 'size is too big') if byte_size > UploadRules.max_bytes(:chat, rule_account)
  end

  def media_file?(file_content_type)
    file_content_type.start_with?('image/', 'video/', 'audio/')
  end
end
