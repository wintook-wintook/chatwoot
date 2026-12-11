# frozen_string_literal: true

# Expediente del cliente — un archivo que se sube a mano: alguien del equipo en la pestaña «Archivos» (upload) o el
# cliente en «Mis documentos» de su portal (portal_upload). Desde 2026-12-11 NO se queda en nuestro servidor: va al
# Google Drive de la empresa (DriveConnection), en Kontrolya / <cliente> / <caso>, y aquí solo guardamos la liga.
# Sin Drive conectado no se puede subir (queda «Agregar liga»). Reglas: UploadRules :document (10 MB, documentos e
# imágenes, contenido real revisado).
#   ClientFiles::Upload.new(account:, io: params[:file], target: { case_ticket: t }, user: u, category_id: 3).call
#   options: user (equipo) o contact (el cliente en su portal), category_id, visible_to_client
class ClientFiles::Upload
  def initialize(account:, io:, target:, **options)
    @account = account
    @io = io
    @target = target
    @user = options[:user]
    @contact = options[:contact]
    @category_id = options[:category_id].presence
    @visible = ActiveModel::Type::Boolean.new.cast(options[:visible_to_client]) || false
  end

  def self.drive_ready?(account) = account.drive_connection.present?

  # Del caso salen su contacto y organización; del contacto, su organización.
  def self.owner_attrs(target)
    ticket = target[:case_ticket]
    contact = target[:contact] || ticket&.contact
    organization = target[:organization] || ticket&.organization || contact&.organization
    { case_ticket: ticket, contact: contact, organization: organization }
  end

  def call
    raise ArgumentError, I18n.t('client_files.errors.no_file') unless @io.respond_to?(:original_filename)

    error = UploadRules.error_for_io(@io, :document)
    raise ArgumentError, error if error

    connection = @account.drive_connection || raise(ArgumentError, I18n.t('client_files.errors.drive_needed'))
    record = ClientFile.new(base_attrs)
    record.validate! # que sea de un cliente y la categoría de la cuenta, antes de subir nada
    record.assign_attributes(drive_attrs(GoogleDrive::Client.new(connection)))
    record.save!
    record
  rescue ActiveRecord::RecordInvalid => e
    raise ArgumentError, e.record.errors.full_messages.join(', ')
  rescue GoogleDrive::Client::Error => e
    raise ArgumentError, e.message
  end

  private

  def base_attrs
    owner_attrs.merge(account: @account, source: @user ? 'upload' : 'portal_upload', direction: @user ? 'team' : 'client',
                      user: @user, sender_contact: @contact, name: @io.original_filename.to_s.first(255), storage: 'drive',
                      external_url: 'https://drive.google.com/', category_id: @category_id,
                      visible_to_client: @user ? @visible : false, occurred_at: Time.current)
  end

  def drive_attrs(client)
    mime = UploadRules.sniff(@io, @io.original_filename)
    folder = client.folder_for(**owner_attrs)
    meta = client.upload(@io, name: @io.original_filename, mime_type: mime, folder_id: folder)
    { external_id: meta['id'], external_url: meta['webViewLink'].presence || "https://drive.google.com/file/d/#{meta['id']}/view",
      mime_type: meta['mimeType'].presence || mime, byte_size: meta['size'].presence&.to_i || @io.size }
  end

  def owner_attrs = self.class.owner_attrs(@target)
end
