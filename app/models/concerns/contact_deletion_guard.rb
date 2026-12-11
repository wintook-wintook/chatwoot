# frozen_string_literal: true

# Un contacto con historia del negocio no se borra (2026-12-09): conversaciones, casos, tareas, citas, cotizaciones,
# contratos, equipos, cobranza, viáticos, encuestas contestadas… El aviso dice lo que tiene y sugiere «Fusionar
# contacto» (si es un duplicado). Se borran solo los que no tienen nada de eso (creados por error, nunca escribieron).
# Lo que solo tiene sentido con el contacto (su liga con la bandeja, notas, seguimientos, sesiones, su enlace del
# portal…) se sigue borrando con él.
#
# No aplica cuando el borrado es a propósito y ya cuida lo suyo: borrar la cuenta (la cuenta ya no existe), fusionar,
# «Deshacer» del Constructor, limpiar una demostración, ejercicios de Mi capacitación y el probador de agentes:
#
#   ContactDeletionGuard.bypass { contact.destroy! }
module ContactDeletionGuard
  extend ActiveSupport::Concern

  # clave (i18n contacts.delete_blocked.*) → [modelo, columna]
  HISTORY = {
    'conversations' => ['Conversation', :contact_id], 'calls' => ['Call', :contact_id],
    'cases' => ['CaseTicket', :contact_id], 'tasks' => ['CaseTask', :contact_id], 'meetings' => ['CaseMeeting', :contact_id],
    'reports' => ['TaskReport', :contact_id], 'recurrences' => ['TaskRecurrence', :contact_id],
    'quotes' => ['Quote', :contact_id], 'contracts' => ['Contract', :contact_id], 'assets' => ['CustomerAsset', :contact_id],
    'maintenance' => ['MaintenancePlan', :contact_id], 'budget' => ['SalesBudgetLine', :contact_id],
    'route_visits' => ['RouteVisit', :contact_id], 'route_stops' => ['SalesRouteStop', :contact_id],
    'units' => ['InventoryUnit', :owner_contact_id], 'collections' => ['ReceivableCustomer', :contact_id],
    'payments' => ['ClientPayment', :contact_id], 'obligations' => ['ObligationAssignment', :contact_id],
    'documents' => ['DocumentRequest', :contact_id], 'expenses' => ['TravelExpense', :contact_id],
    'advances' => ['TravelAdvance', :contact_id], 'surveys' => ['SurveyResponse', :contact_id],
    'events' => ['EventAttendee', :contact_id]
  }.freeze
  KEY = :contact_deletion_guard_off

  included do
    before_destroy :keep_contact_with_history, prepend: true
  end

  def self.bypass
    before = Thread.current[KEY]
    Thread.current[KEY] = true
    yield
  ensure
    Thread.current[KEY] = before
  end

  def self.off? = Thread.current[KEY] == true

  # «No se puede borrar: tiene 3 conversaciones, 2 casos y 1 cotización. …»
  def self.message(counts)
    parts = counts.map { |key, n| I18n.t("contacts.delete_blocked.#{key}", count: n) }
    I18n.t('contacts.delete_blocked.message', items: parts.to_sentence(words_connector: ', ', last_word_connector: ' y '))
  end

  # { 'conversations' => 3, 'cases' => 2 } (solo lo que tiene).
  def history_counts
    HISTORY.each_with_object({}) do |(key, (model, column)), out|
      count = model.constantize.where(column => id).count
      out[key] = count if count.positive?
    end
  end

  private

  def keep_contact_with_history
    return if ContactDeletionGuard.off? || !Account.exists?(account_id) # la cuenta se está borrando

    counts = history_counts
    return if counts.empty?

    errors.add(:base, ContactDeletionGuard.message(counts))
    throw(:abort)
  end
end
