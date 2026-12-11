# frozen_string_literal: true

# Tablero de control (BI0, seguridad del sistema administrativo) — con la conexión en «solo lectura» (read_only, que
# antes nadie revisaba) solo corre UNA consulta que empieza con SELECT o WITH y no trae nada que escriba o ejecute
# (INSERT, UPDATE, DELETE, MERGE, DROP, ALTER, CREATE, TRUNCATE, EXEC/EXECUTE, GRANT, REVOKE, SELECT … INTO). Se revisa
# sin el texto entre comillas. Del lado del sistema administrativo se recomienda además un usuario de solo lectura.
module ExternalDb::ReadOnlyGuard
  class Blocked < StandardError; end

  WRITES = /\b(insert|update|delete|merge|drop|alter|create|truncate|exec|execute|grant|revoke|into|upsert|replace)\b/i
  START = /\A\s*(select|with)\b/i

  module_function

  def check!(sql)
    bare = sql.to_s.gsub(/'(?:[^']|'')*'/, "''").gsub(%r{/\*.*?\*/}m, ' ').gsub(/--[^\n]*/, ' ').strip.delete_suffix(';')
    raise Blocked, I18n.t('external_db.read_only.not_select') unless bare.match?(START)
    raise Blocked, I18n.t('external_db.read_only.one_statement') if bare.include?(';')
    raise Blocked, I18n.t('external_db.read_only.writes', word: Regexp.last_match(1).upcase) if bare =~ WRITES
  end
end
