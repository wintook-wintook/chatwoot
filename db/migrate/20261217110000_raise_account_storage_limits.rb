# 2026-12-16: el almacenamiento por omisión pasa de 2 a 5 GB (Accounts::StorageUsage::DEFAULT_GB) y el tope de archivos
# en conversaciones es 16 MB (UploadRules::CHAT_DEFAULT_MB). Las cuentas sin valor propio ya toman esos números solas;
# aquí se suben las que tengan guardado uno menor. Nunca se baja a nadie. Sin vuelta atrás: no se sabe qué tenían.
class RaiseAccountStorageLimits < ActiveRecord::Migration[7.0]
  MINIMUMS = { 'storage_gb' => 5, 'chat_file_mb' => 16 }.freeze

  class MigrationAccount < ApplicationRecord
    self.table_name = 'accounts'
  end

  def up
    MigrationAccount.where.not(limits: nil).find_each do |account|
      limits = account.limits.is_a?(Hash) ? account.limits.dup : {}
      changed = false
      MINIMUMS.each do |key, minimum|
        value = limits[key]
        next if value.blank? || value.to_f >= minimum

        limits[key] = minimum
        changed = true
      end
      account.update_columns(limits: limits) if changed # rubocop:disable Rails/SkipsModelValidations -- solo el dato, sin callbacks
    end
  end

  def down; end
end
