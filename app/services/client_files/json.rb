# frozen_string_literal: true

# Expediente del cliente — un archivo para la pantalla, Dali y el portal.
module ClientFiles::Json
  module_function

  def item(file, grant: nil, user: nil)
    file.slice(:id, :name, :source, :direction, :storage, :visible_to_client, :occurred_at).symbolize_keys
        .merge(file.external? ? external(file) : local(file.blob))
        .merge(can_delete: deletable?(file, grant, user)).merge(links(file))
  end

  def local(blob)
    { content_type: blob.content_type, byte_size: blob.byte_size, url: blob_path(blob, 'attachment'),
      view_url: blob_path(blob, 'inline'), thumb_url: thumb(blob) }
  end

  # En Drive o una liga: se abre allá (con los permisos de Google).
  def external(file)
    { content_type: file.mime_type, byte_size: file.byte_size, url: file.external_url, view_url: file.external_url, thumb_url: nil }
  end

  # A qué está ligado: categoría, caso, contacto, organización, conversación y quién lo subió o mandó.
  def links(file)
    { category: ref(file.category, :name), case: ref(file.case_ticket, :folio, :title), contact: ref(file.contact, :name),
      organization: ref(file.organization, :name), conversation_id: file.conversation&.display_id,
      by: file.user&.name || file.sender_contact&.name }
  end

  def ref(record, *fields) = record && { id: record.id }.merge(fields.index_with { |field| record.public_send(field) })

  def blob_path(blob, disposition) = routes.rails_blob_path(blob, disposition: disposition, only_path: true)

  def thumb(blob)
    return nil unless blob.variable?

    routes.rails_representation_path(blob.variant(resize_to_limit: [240, 240]), only_path: true)
  rescue StandardError
    nil
  end

  # Borrar de verdad (del expediente; en Drive se queda) solo lo que se agregó aquí, y solo quien lo agregó o el Administrador.
  def deletable?(file, grant, user)
    file.team_added? && grant.present? && (grant.admin? || file.user_id == user&.id)
  end

  def routes = Rails.application.routes.url_helpers

  def includes = [:blob, :category, :case_ticket, :contact, :organization, :conversation, :user, :sender_contact]
end
