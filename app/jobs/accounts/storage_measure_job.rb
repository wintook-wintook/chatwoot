# frozen_string_literal: true

# Mide de nuevo el almacenamiento de una cuenta (al abrir Ajustes con una medición de más de una hora).
class Accounts::StorageMeasureJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    account = Account.find_by(id: account_id)
    Accounts::StorageUsage.new(account).measure! if account
  end
end
