# frozen_string_literal: true

# Asistente (Dali) — expediente del cliente (confirmado). Se incluye en Assistant::Executor.
#   run_send_client_file   manda un archivo por la conversación del cliente y queda «visible al cliente». Si está en
#                          nuestro servidor, el mensaje lleva el mismo (no se copia); si está en el Google Drive de la
#                          empresa, se baja de Drive y se adjunta (el cliente no tiene acceso a ese Drive); si es una
#                          liga, va la liga en el texto.
#   run_add_client_link    agrega una liga al expediente (ClientFiles::Link).
#   run_create_client_doc  crea un Google Doc, Sheet o Slides vacío en la carpeta del cliente o del caso y lo liga.
module Assistant::ClientFileRunner
  def run_send_client_file(payload)
    raise Assistant::Executor::Refused, 'No tienes permiso para escribir en Conversaciones.' unless @grant.writable?(:conversations)

    file = @tools.client_file_scope.visible.find(payload['file_id'])
    conversation = @tools.find_conversation(payload['conversation_id'])
    unless conversation.can_reply?
      raise Assistant::Executor::Refused,
            'Pasaron más de 24 h desde su último mensaje: no se le puede mandar un archivo.'
    end

    Messages::MessageBuilder.new(@user, conversation, client_file_message(file, payload['message'].to_s)).perform
    file.update!(visible_to_client: true)
    done("«#{file.name}» enviado a #{conversation.contact&.name}", "#{base}/conversations/#{conversation.display_id}")
  end

  def run_add_client_link(payload)
    target = @tools.client_link_target(payload)
    file = ClientFiles::Link.new(account: @account, target: target, user: @user, url: payload['url'], name: payload['name'],
                                 category_id: payload['category_id']).call
    owner = target[:case_ticket]&.folio || file.contact&.name || file.organization&.name
    done("Liga «#{file.name}» en el expediente de #{owner}", nil)
  end

  def run_create_client_doc(payload)
    target = @tools.client_link_target(payload)
    file = ClientFiles::Link.new(account: @account, target: target, user: @user, new_kind: payload['kind'], name: payload['name'],
                                 category_id: payload['category_id']).call
    owner = target[:case_ticket]&.folio || file.contact&.name || file.organization&.name
    done("«#{file.name}» creado en el expediente de #{owner}", file.external_url)
  rescue ArgumentError => e
    raise Assistant::Executor::Refused, e.message
  end

  private

  def client_file_message(file, text)
    params = { content: text, message_type: 'outgoing' }
    return params.merge(attachments: [file.blob.signed_id]) unless file.external?
    return params.merge(content: [text, file.external_url].compact_blank.join("\n")) unless file.drive? && file.external_id

    params.merge(attachments: [drive_upload(file)])
  end

  # De Drive a un archivo del mensaje (reglas de conversaciones: 16 MB).
  def drive_upload(file)
    body, type, exported = GoogleDrive::Client.new(@account.drive_connection).download(file.external_id, file.mime_type)
    name = exported ? "#{File.basename(file.name, '.*')}.#{Rack::Mime::MIME_TYPES.invert[type]&.delete('.') || 'pdf'}" : file.name
    if body.bytesize > UploadRules.max_bytes(:chat, @account)
      raise Assistant::Executor::Refused, "«#{file.name}» pesa más de #{UploadRules.max_mb(:chat, @account)} MB: mándale la liga."
    end

    ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new.tap { |t| t.binmode.write(body) && t.rewind },
                                           filename: name, type: type)
  rescue GoogleDrive::Client::Error, NoMethodError
    raise Assistant::Executor::Refused, 'No pude traer ese archivo de Google Drive (¿sigue conectado?).'
  end
end
