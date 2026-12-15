# frozen_string_literal: true

# Reglas de archivos (2026-12-11) para los modelos que guardan archivos: tipo permitido, contenido real y tamaño
# (UploadRules), y si quota: true, que la empresa no haya llegado a su límite de almacenamiento (solo lo que sube el
# equipo; lo que manda el cliente nunca se bloquea por espacio). Solo revisa los archivos nuevos.
#
#   include UploadRulesCheck
#   upload_rules :file, context: :field, quota: true
module UploadRulesCheck
  extend ActiveSupport::Concern

  class_methods do
    def upload_rules(*names, context: :field, quota: false)
      validate { names.each { |name| check_upload_rules(name, context, quota) } }
    end
  end

  private

  def check_upload_rules(name, context, quota)
    blobs = new_upload_blobs(name)
    return if blobs.empty?

    error = blobs.lazy.filter_map { |blob| upload_rule_error(blob, context) }.first
    error ||= quota_error(blobs) if quota
    errors.add(name, error) if error
  end

  def quota_error(blobs) = account && Accounts::StorageUsage.block_reason(account, blobs.sum(&:byte_size))

  def upload_rule_error(blob, context)
    UploadRules.error_for(name: blob.filename.to_s, content_type: blob.content_type, size: blob.byte_size, context: context)
  end

  def new_upload_blobs(name)
    change = attachment_changes[name.to_s]
    return [] unless change
    return Array(change.blobs) if change.respond_to?(:blobs)

    Array(change.try(:blob))
  end
end
