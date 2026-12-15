# frozen_string_literal: true

# Borrar adjuntos viejos de las conversaciones (2026-12-11) — APAGADO por omisión. Si la empresa lo prende en
# Ajustes › Tu empresa (custom_attributes['attachment_retention_months'] = 6, 12 o 24), cada noche se borra el archivo
# de los adjuntos de mensajes más viejos que eso. El mensaje se queda y en su lugar dice «Archivo vencido…»; su renglón
# del expediente se va con el archivo. Solo adjuntos de conversaciones: evidencias, comprobantes y lo demás no.
class Accounts::AttachmentRetention
  MONTHS = [6, 12, 24].freeze
  BATCH = 500

  def initialize(account)
    @account = account
  end

  def self.months(account)
    value = account.custom_attributes['attachment_retention_months'].to_i
    MONTHS.include?(value) ? value : nil
  end

  def call
    months = self.class.months(@account)
    return 0 unless months

    title = I18n.t('upload_rules.expired_title', months: months)
    count = 0
    expired(months).find_each(batch_size: BATCH) do |attachment|
      attachment.file.purge
      attachment.update_columns(file_type: Attachment.file_types[:fallback], fallback_title: title) # rubocop:disable Rails/SkipsModelValidations
      count += 1
    end
    count
  end

  private

  def expired(months)
    Attachment.where(account_id: @account.id).where(created_at: ...months.months.ago)
              .where(id: ActiveStorage::Attachment.where(record_type: 'Attachment', name: 'file').select(:record_id))
  end
end
