# frozen_string_literal: true

# Expediente del cliente — mete al expediente un archivo recién adjuntado (ClientFiles::Hook → ClientFiles::Indexer).
class ClientFiles::IndexJob < ApplicationJob
  queue_as :low

  def perform(storage_attachment_id)
    attachment = ActiveStorage::Attachment.find_by(id: storage_attachment_id)
    ClientFiles::Indexer.new(attachment).call if attachment
  end
end
