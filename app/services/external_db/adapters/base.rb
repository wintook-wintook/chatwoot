# frozen_string_literal: true

# @query_databases — interfaz común de los adaptadores de ERP (solo lectura).
class ExternalDb::Adapters::Base
  ConnectionError = Class.new(StandardError)

  def initialize(connection_record)
    @conn = connection_record
  end

  # Devuelve un string con la versión/identidad del servidor (para "probar conexión").
  def ping
    raise NotImplementedError
  end

  # Ejecuta un SELECT ya armado. `binds` = parámetros posicionales (solo Firebird).
  # Devuelve un Array de Hash con claves de columna (String).
  def select(_sql, _binds = [])
    raise NotImplementedError
  end

  # Renderiza un literal seguro para SQL inline (lo usa el adaptador sin bind nativo).
  def literal(_value, _type)
    raise NotImplementedError
  end

  # true si el adaptador hace binding por sustitución inline (MSSQL) en vez de `?`.
  def inline_binds?
    false
  end

  def close; end

  # El tope de renglones dentro de la consulta (2026-12-11): «SELECT [DISTINCT] …» → con FIRST/TOP. Lo que no empieza
  # con SELECT (WITH …) o ya trae su tope se queda igual (el QueryRunner igual corta en Ruby).
  def limit_rows(sql, limit)
    return sql unless limit.to_i.positive? && sql.match?(/\A\s*select\b/i) && !sql.match?(/\A\s*select\s+(distinct\s+)?(first|top)\b/i)

    sql.sub(/\A(\s*select\s+(?:distinct\s+)?)/i) { "#{Regexp.last_match(1)}#{limit_clause(limit.to_i)} " }
  end

  def limit_clause(limit) = "TOP (#{limit})"

  # Segundos máximos de una consulta (options['timeout'], 20 por omisión).
  def timeout_seconds = (@conn.options['timeout'].presence || 20).to_i.clamp(1, 300)
end
