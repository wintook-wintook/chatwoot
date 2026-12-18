# frozen_string_literal: true

# CrmZeus S3 — clientes ya sincronizados que en el ERP se dieron de baja (o ya no existen): quedan Inactivos en Wintook
# (decisión del usuario 2026-12-18, como los artículos de S2; master2 no lo hace). No se borran: conservan su liga,
# contactos y cotizaciones. El motivo distingue esta baja de la que alguien hizo a mano: si el ERP lo reactiva, solo la
# de la sincronización se quita (CustomerWriter).
class Crm::Sync::CustomerRetirement
  REASON = 'Dado de baja en el ERP'

  def self.retired(organizations) = organizations.where(status: :inactive, suspension_reason: REASON)

  def initialize(account, user = nil)
    @account = account
    @user = user
  end

  # [{ 'erp_id', 'code', 'name' }] por dar de baja. Con `code`, solo ese. Si el ERP no devuelve ningún activo, ninguno:
  # parece un error de lectura, no que se acabaron los clientes.
  def rows(reader, filters)
    organizations = linked(filters.to_h.symbolize_keys[:code].to_s.strip)
    return [] unless organizations.exists?

    active = reader.customer_index.pluck('erp_id').to_set
    return [] if active.empty?

    organizations.order(:key).pluck(:erp_id, :key, :name).reject { |erp_id,| active.include?(erp_id) }
                 .map { |erp_id, key, name| { 'erp_id' => erp_id, 'code' => key, 'name' => name } }
  end

  def write(row)
    organization = @account.organizations.find_by(erp_id: row.to_h.stringify_keys['erp_id'].presence)
    raise Crm::Sync::Error, 'El cliente no está ligado al ERP.' unless organization&.erp_id

    organization.update!(status: :inactive, suspended_on: Date.current, suspension_reason: REASON, updated_by: @user)
    ['dado de baja']
  rescue ActiveRecord::RecordInvalid => e
    raise Crm::Sync::Error, e.record.errors.full_messages.to_sentence
  end

  private

  def linked(code)
    organizations = @account.organizations.where.not(erp_id: nil).where.not(status: :inactive)
    code.present? ? organizations.where('LOWER(key) = ?', code.downcase) : organizations
  end
end
