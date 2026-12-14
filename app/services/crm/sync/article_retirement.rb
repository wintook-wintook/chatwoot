# frozen_string_literal: true

# CrmZeus S2 — artículos ya sincronizados que en el ERP se dieron de baja (o ya no existen): se dan de baja en Wintook.
# No se borran: conservan su liga y sus cotizaciones. El motivo distingue esta baja de la que alguien hizo a mano: si el
# ERP lo reactiva, solo la de la sincronización se quita (ArticleWriter). Decisión del usuario; master2 no lo hace.
class Crm::Sync::ArticleRetirement
  REASON = 'Dado de baja en el ERP'

  def self.retired(items) = items.where(status: :inactive, suspension_reason: REASON)

  def initialize(account, user = nil)
    @account = account
    @user = user
  end

  # [{ 'erp_id', 'code', 'name' }] por dar de baja. Con `code`, solo ese. Con clasificación, ninguno: Wintook no guarda la
  # del artículo. Si el ERP no devuelve ningún activo tampoco: parece un error de lectura, no que se acabó el catálogo.
  def rows(reader, filters)
    filters = filters.to_h.symbolize_keys
    return [] if filters[:classification_id].present?

    items = linked_items(filters[:code].to_s.strip)
    return [] unless items.exists?

    active = reader.article_index.pluck('erp_id').to_set
    return [] if active.empty?

    items.order(:sku).pluck(:erp_id, :sku, :name).reject { |erp_id,| active.include?(erp_id) }
         .map { |erp_id, sku, name| { 'erp_id' => erp_id, 'code' => sku, 'name' => name } }
  end

  def write(row)
    item = @account.catalog_items.find_by(erp_id: row.to_h.stringify_keys['erp_id'].presence)
    raise Crm::Sync::Error, 'El artículo no está ligado al ERP.' unless item&.erp_id

    item.update!(status: :inactive, suspended_on: Date.current, suspension_reason: REASON, updated_by: @user)
    ['dado de baja']
  rescue ActiveRecord::RecordInvalid => e
    raise Crm::Sync::Error, e.record.errors.full_messages.to_sentence
  end

  private

  def linked_items(code)
    items = @account.catalog_items.where.not(erp_id: nil).where.not(status: :inactive)
    code.present? ? items.where('LOWER(sku) = ?', code.downcase) : items
  end
end
