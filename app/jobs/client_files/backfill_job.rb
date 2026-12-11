# frozen_string_literal: true

# Expediente del cliente — mete los archivos que ya había en una cuenta (ClientFiles::Backfill).
class ClientFiles::BackfillJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find_by(id: account_id)
    ClientFiles::Backfill.new(account).call if account
  end
end
