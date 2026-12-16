# frozen_string_literal: true

# Almacenamiento por cuenta (2026-12-11) — cuánto guarda cada empresa en nuestro servidor y su límite.
# Cuenta todo lo que la cuenta tiene guardado (adjuntos de conversaciones, evidencias, comprobantes, logos…): cada
# archivo una vez aunque esté ligado en varios lados. Lo que va al Google Drive de la empresa no cuenta: no es nuestro.
#
#   límite      accounts.limits['storage_gb'] (lo cambia el Super Admin por cuenta); sin él, DEFAULT_GB
#   medición    accounts.custom_attributes['storage_bytes' / 'storage_measured_at']: la mide Accounts::StorageUsageJob
#               cada noche y al abrir Ajustes si tiene más de una hora; cada subida a mano la suma al momento
#   al 80 %     el Administrador ve el aviso amarillo arriba (StorageBanner); al 100 % rojo y se bloquea lo que el
#               equipo sube a mano (conversaciones y evidencias de campo). NUNCA se bloquea lo que manda el cliente.
#
#   Accounts::StorageUsage.new(account).payload   → { used, limit, percent, level, measured_at }
#   Accounts::StorageUsage.new(account).full?(bytes_extra)
class Accounts::StorageUsage
  DEFAULT_GB = 5 # 2026-12-16: antes 2
  STALE = 1.hour
  WARN_PERCENT = 80

  def initialize(account)
    @account = account
  end

  def self.payload(account) = new(account).payload

  # El motivo para no dejar subir algo a mano, o nil.
  def self.block_reason(account, extra_bytes = 0)
    usage = new(account)
    return nil unless usage.full?(extra_bytes)

    I18n.t('upload_rules.over_quota', used: human(usage.used), limit: human(usage.limit))
  end

  def self.human(bytes) = ActiveSupport::NumberHelper.number_to_human_size(bytes, precision: 2)

  def limit
    gb = @account.limits.is_a?(Hash) ? @account.limits['storage_gb'] : nil
    (gb.presence || ENV.fetch('ACCOUNT_STORAGE_GB', DEFAULT_GB)).to_f * 1.gigabyte
  end

  def used = @account.custom_attributes['storage_bytes'].to_i

  def percent = limit.positive? ? ((used * 100.0) / limit).round(1) : 0

  def full?(extra_bytes = 0) = used + extra_bytes.to_i >= limit

  def level
    return 'full' if percent >= 100
    return 'warn' if percent >= WARN_PERCENT

    'ok'
  end

  def payload
    { used: used, limit: limit.to_i, percent: percent, level: level,
      measured_at: @account.custom_attributes['storage_measured_at'] }
  end

  def stale?
    at = @account.custom_attributes['storage_measured_at']
    at.blank? || Time.zone.parse(at.to_s) < STALE.ago
  end

  # Lo mide de nuevo y lo guarda (sin tocar updated_at de la cuenta).
  def measure!
    attrs = @account.custom_attributes.merge('storage_bytes' => count_bytes, 'storage_measured_at' => Time.current.iso8601)
    @account.update_columns(custom_attributes: attrs) # rubocop:disable Rails/SkipsModelValidations
    @account.custom_attributes = attrs
    self
  end

  # Una subida a mano que ya se guardó: se suma sin volver a medir todo.
  def add!(bytes)
    return if bytes.to_i <= 0

    Account.where(id: @account.id).update_all( # rubocop:disable Rails/SkipsModelValidations
      ["custom_attributes = jsonb_set(coalesce(custom_attributes, '{}'), '{storage_bytes}', " \
       "to_jsonb(coalesce((custom_attributes->>'storage_bytes')::bigint, 0) + ?))", bytes.to_i]
    )
    @account.custom_attributes['storage_bytes'] = used + bytes.to_i
  end

  private

  # Suma cada archivo (blob) una vez: los que cuelgan de un registro con account_id de esta cuenta, y los de la
  # cuenta misma (logo, exportaciones).
  def count_bytes
    sql = "SELECT COALESCE(SUM(byte_size), 0) FROM active_storage_blobs WHERE id IN (#{blob_ids_sql})"
    ActiveRecord::Base.connection.select_value(sql).to_i
  end

  def blob_ids_sql
    parts = ["SELECT blob_id FROM active_storage_attachments WHERE record_type = 'Account' AND record_id = #{@account.id.to_i}"]
    record_types.each do |klass|
      parts << "SELECT a.blob_id FROM active_storage_attachments a JOIN #{klass.quoted_table_name} r ON r.id = a.record_id " \
               "WHERE a.record_type = #{ActiveRecord::Base.connection.quote(klass.name)} AND r.account_id = #{@account.id.to_i}"
    end
    parts.join(' UNION ')
  end

  def record_types
    ActiveStorage::Attachment.distinct.pluck(:record_type).filter_map do |name|
      klass = name.safe_constantize
      klass if klass.is_a?(Class) && klass < ActiveRecord::Base && klass.column_names.include?('account_id')
    end
  end
end
