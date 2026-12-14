# frozen_string_literal: true

# CrmZeus S1 — lector de un ERP: solo SELECT (la conexión es de solo lectura). Cada ERP traduce sus consultas y
# devuelve hashes normalizados, iguales para todos, que escriben los Crm::Sync::*Writer.
class Crm::Sync::Readers::Base
  def initialize(connection)
    @connection = connection
  end

  # { 'guid' => …, 'rfc' => …, 'name' => … } — la empresa a la que apunta la conexión (huella).
  def company
    raise NotImplementedError
  end

  # [{ key:, rows: [...] }, …] en el orden en que se sincronizan (cada sección depende de las anteriores).
  def catalogs
    raise NotImplementedError
  end

  # [{ 'erp_id', 'code', 'name' }] — vendedores del ERP, para ligarlos con usuarios (Crm::Sync::SellerLinks).
  def sellers
    raise NotImplementedError
  end

  def close
    @adapter&.close
  end

  private

  def adapter
    @adapter ||= ExternalDb::AdapterFactory.build(@connection)
  end

  def select(sql)
    adapter.select(sql).map { |row| row.transform_values { |value| value.is_a?(String) ? value.strip : value } }
  end
end
