# Soporte: configuración o código · G0 (docs/soporte_configuracion_o_codigo_plan.md §4): un error interno y dónde ocurrió.
# Lo captura Support::InternalErrors y lo guarda Support::RecordInternalErrorJob; se borra a los RETENTION días
# (Support::ErrorEventsCleanupJob). Nunca lleva el texto del cliente, los argumentos ni llaves.
#   level   error = falla · warning = el código siguió con su plan B (el mismo nivel con que ya se escribía en el registro)
#   source  screen | job | tracker | agent_1 | agent_2
#   frames  solo líneas nuestras, de la más cercana al error a la más lejana: « archivo:línea método »
class SupportInternalError < ApplicationRecord
  RETENTION = 14.days
  SOURCES = %w[screen job tracker agent_1 agent_2].freeze
  LEVELS = %w[error warning].freeze

  belongs_to :account, optional: true

  validates :source, inclusion: { in: SOURCES }
  validates :level, inclusion: { in: LEVELS }

  # Uno por error distinto (fingerprint); si se repite, suma.
  def self.store!(attrs)
    row = new(attrs.merge(last_at: attrs.fetch(:first_at)))
    row.validate!
    upsert(row.attributes.except('id', 'occurrences'), unique_by: :fingerprint, record_timestamps: false, # rubocop:disable Rails/SkipsModelValidations
                                                       on_duplicate: Arel.sql(<<~SQL.squish))
                                                         occurrences = support_internal_errors.occurrences + 1,
                                                         last_at = GREATEST(support_internal_errors.last_at, EXCLUDED.last_at)
                                                       SQL
  end
end
