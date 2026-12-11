# frozen_string_literal: true

# Almacenamiento por cuenta (2026-12-11, una vez en la noche): mide lo que guarda cada cuenta y, en las que prendieron
# «Borrar adjuntos viejos» (custom_attributes['attachment_retention_months']), borra los adjuntos de conversaciones
# más viejos. Ver Accounts::StorageUsage y Accounts::AttachmentRetention.
class Accounts::StorageJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.find_each do |account|
      Accounts::AttachmentRetention.new(account).call
      Accounts::StorageUsage.new(account).measure!
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end
end
