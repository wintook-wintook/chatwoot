# frozen_string_literal: true

# CrmZeus S2 — qué artículos del ERP se traen, con los filtros de la pantalla syncUM de master2:
#
#   before             «Fecha de última sincronización»: los nunca sincronizados o sincronizados antes de ese momento
#   limit              «Los primeros N»
#   code               «Código»: solo ese, sin ver la fecha
#   classification_id  Clasificación 1 (solo CONTPAQi)
#
# Orden de master2: los kits al final (necesitan a sus componentes) y, en cada grupo, primero los nunca sincronizados.
# Así, si se corta a la mitad, la siguiente vez sigue con los que faltan.
class Crm::Sync::ArticleSelection
  def initialize(account, reader, filters)
    @account = account
    @reader = reader
    @filters = filters.to_h.symbolize_keys
  end

  def rows
    code = @filters[:code].to_s.strip.presence
    ids = pending(@reader.article_index(code: code, classification_id: @filters[:classification_id]), all: code.present?)
    ids = ids.first(limit) if limit && !code
    ids.empty? ? [] : @reader.articles(ids)
  end

  private

  def pending(index, all:)
    index = index.reject { |row| synced[row['erp_id']] && synced[row['erp_id']] >= before } unless all
    index.sort_by.with_index { |row, position| [row['kit'] ? 1 : 0, synced[row['erp_id']].to_f, position] }.pluck('erp_id')
  end

  # { erp_id => erp_synced_at }. Los que la sincronización dio de baja cuentan como nunca sincronizados: si el ERP los
  # reactivó, se traen sin importar la fecha.
  def synced
    @synced ||= begin
      items = @account.catalog_items.where.not(erp_id: nil)
      items.pluck(:erp_id, :erp_synced_at).to_h.except(*Crm::Sync::ArticleRetirement.retired(items).pluck(:erp_id))
    end
  end

  def before
    @before ||= begin
      value = @filters[:before]
      value.blank? ? Time.current : Time.zone.parse(value.to_s)
    rescue ArgumentError
      nil
    end || raise(Crm::Sync::Error, 'La fecha de última sincronización no es válida.')
  end

  def limit
    return if @filters[:limit].blank?

    number = @filters[:limit].to_i
    number.positive? ? number : raise(Crm::Sync::Error, 'La cantidad de registros no es válida.')
  end
end
