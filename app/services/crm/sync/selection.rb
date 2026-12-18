# frozen_string_literal: true

# CrmZeus S2/S3 — qué registros del ERP se traen, con los filtros de la pantalla syncUM de master2:
#
#   before  «Fecha de última sincronización»: los nunca sincronizados o sincronizados antes de ese momento
#   limit   «Los primeros N»
#   code    «Código»: solo ese, sin ver la fecha
#
# Orden: por grupo (#group; p. ej. los kits al final) y, en cada uno, primero los nunca sincronizados. Así, si se corta
# a la mitad, la siguiente vez sigue con los que faltan. Las subclases dicen de dónde leer y qué está ligado.
class Crm::Sync::Selection
  def initialize(account, reader, filters)
    @account = account
    @reader = reader
    @filters = filters.to_h.symbolize_keys
  end

  def rows
    code = @filters[:code].to_s.strip.presence
    ids = pending(index(code), all: code.present?)
    ids = ids.first(limit) if limit && !code
    ids.empty? ? [] : fetch(ids)
  end

  private

  # [{ 'erp_id', … }] de los activos del ERP.
  def index(_code) = raise(NotImplementedError)
  # Los registros completos de esos ids.
  def fetch(_ids) = raise(NotImplementedError)
  # Los registros de Wintook ligados al ERP (con erp_id y erp_synced_at).
  def linked = raise(NotImplementedError)
  # erp_id de los que dio de baja la sincronización: cuentan como nunca sincronizados (si el ERP los reactivó, se traen).
  def retired_ids = []
  def group(_row) = 0

  def pending(index, all:)
    index = index.reject { |row| synced[row['erp_id']] && synced[row['erp_id']] >= before } unless all
    index.sort_by.with_index { |row, position| [group(row), synced[row['erp_id']].to_f, position] }.pluck('erp_id')
  end

  # { erp_id => erp_synced_at }
  def synced
    @synced ||= linked.pluck(:erp_id, :erp_synced_at).to_h.except(*retired_ids)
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
