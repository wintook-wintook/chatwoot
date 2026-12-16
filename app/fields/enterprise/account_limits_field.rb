require 'administrate/field/base'

class Enterprise::AccountLimitsField < Administrate::Field::Base
  # Siempre los cuatro, aunque la cuenta no tenga alguno (vacío = el de por omisión). El tope de archivos en
  # conversaciones va junto al almacenamiento (2026-12-16).
  KEYS = %w[agents inboxes storage_gb chat_file_mb].freeze
  # Lo que se ve en el Súper Administrador (el valor por omisión entre paréntesis).
  LABELS = {
    'agents' => 'Usuarios', 'inboxes' => 'Bandejas',
    'storage_gb' => 'Almacenamiento máximo (GB; vacío = 2)',
    'chat_file_mb' => 'Archivos en conversaciones (MB por archivo; vacío = 16, máximo 100)'
  }.freeze

  def to_s
    KEYS.index_with { nil }.merge(data.is_a?(Hash) ? data.stringify_keys : {}).to_json
  end

  def self.label(key) = LABELS.fetch(key.to_s, key.to_s)
end
