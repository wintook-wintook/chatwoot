# frozen_string_literal: true

# Expediente del cliente — mete al expediente los archivos que ya había (los de antes de que existiera), con las mismas
# reglas que ClientFiles::Indexer. Se puede correr varias veces: lo que ya está no se repite.
#   rake client_files:backfill            (todas las cuentas)
#   ClientFiles::Backfill.new(account).call
class ClientFiles::Backfill
  BATCH = 500

  # La primera vez que alguien abre «Archivos» en una cuenta se encola la carga (una sola vez; la marca vive en Redis).
  def self.enqueue_once(account)
    ClientFiles::BackfillJob.perform_later(account.id) if Redis::Alfred.set("client_files:backfill:#{account.id}", 1, nx: true)
  rescue StandardError => e
    Rails.logger.warn("[ClientFiles::Backfill] #{e.message}")
  end

  def initialize(account)
    @account = account
  end

  # → cuántos archivos nuevos entraron
  def call
    before = @account.client_files.count
    ClientFiles::Indexer::INDEXED.each do |record_type, names|
      attachments(record_type, names).find_each(batch_size: BATCH) do |attachment|
        ClientFiles::Indexer.new(attachment).call
      rescue StandardError => e
        Rails.logger.warn("[ClientFiles::Backfill] #{attachment.id}: #{e.message}")
      end
    end
    @account.client_files.count - before
  end

  private

  def attachments(record_type, names)
    model = record_type.constantize
    ActiveStorage::Attachment.where(record_type: record_type, name: names, record_id: model.where(account_id: @account.id).select(:id))
                             .where.not(id: ClientFile.where(account_id: @account.id).where.not(storage_attachment_id: nil)
                                                      .select(:storage_attachment_id))
                             .includes(:blob)
  end
end
