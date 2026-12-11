# frozen_string_literal: true

# Expediente del cliente — «Agregar liga» (2026-12-11): una liga a un Google Doc, Sheet, archivo de Drive o cualquier
# página, o un archivo que se eligió con «Elegir de Drive» (drive_file_id: tomamos nombre, tipo y liga de Google).
# No se guarda ningún archivo; se borra del expediente sin tocar el original.
# «Nuevo» (new_kind: document | spreadsheet | presentation): crea un Google Doc, Sheet o Slides vacío en el Drive de la
# empresa, en la carpeta de donde se está (Kontrolya / cliente / caso), y deja su liga.
#   ClientFiles::Link.new(account:, target: { case_ticket: t }, user: u, url:, name:, category_id:,
#                         visible_to_client:, drive_file_id:, new_kind:).call
class ClientFiles::Link
  GOOGLE = %r{\Ahttps://(docs|drive|sheets|slides)\.google\.com/}i

  def initialize(account:, target:, user:, **options)
    @account = account
    @target = target
    @user = user
    @options = options
  end

  def call
    attrs = if @options[:new_kind].present? then new_attrs
            elsif @options[:drive_file_id].present? then drive_attrs
            else
              url_attrs
            end
    record = ClientFile.new(owner_attrs.merge(attrs).merge(
                              account: @account, source: 'link', direction: 'team', user: @user, occurred_at: Time.current,
                              category_id: @options[:category_id].presence,
                              visible_to_client: ActiveModel::Type::Boolean.new.cast(@options[:visible_to_client]) || false
                            ))
    record.save!
    record
  rescue ActiveRecord::RecordInvalid => e
    raise ArgumentError, e.record.errors.full_messages.join(', ')
  rescue GoogleDrive::Client::Error => e
    raise ArgumentError, e.message
  end

  private

  def url_attrs
    url = @options[:url].to_s.strip
    uri = URI.parse(url)
    raise ArgumentError, I18n.t('client_files.errors.bad_url') unless %w[http https].include?(uri.scheme) && uri.host.present?

    { storage: GOOGLE.match?(url) ? 'drive' : 'link', external_url: url, name: (@options[:name].presence || name_from(uri)).to_s.first(255) }
  rescue URI::InvalidURIError
    raise ArgumentError, I18n.t('client_files.errors.bad_url')
  end

  def drive_attrs = meta_attrs(drive_client.file(@options[:drive_file_id].to_s))

  def new_attrs
    name = @options[:name].to_s.strip.presence || I18n.t("client_files.new_names.#{@options[:new_kind]}", default: nil)
    raise ArgumentError, I18n.t('client_files.errors.bad_kind') unless GoogleDrive::Client::NATIVE.key?(@options[:new_kind].to_s) && name

    client = drive_client
    meta_attrs(client.create(name: name.first(255), kind: @options[:new_kind], folder_id: client.folder_for(**owner_attrs)))
  end

  def drive_client
    connection = @account.drive_connection || raise(ArgumentError, I18n.t('client_files.errors.drive_needed'))
    GoogleDrive::Client.new(connection)
  end

  def meta_attrs(meta)
    { storage: 'drive', external_id: meta['id'], external_url: meta['webViewLink'], mime_type: meta['mimeType'],
      byte_size: meta['size'].presence&.to_i, name: (@options[:name].presence || meta['name']).to_s.first(255) }
  end

  def name_from(uri)
    last = uri.path.to_s.split('/').compact_blank.last
    last && last.length > 3 && last.length < 80 && last.exclude?('edit') ? CGI.unescape(last) : uri.host
  end

  def owner_attrs = ClientFiles::Upload.owner_attrs(@target)
end
