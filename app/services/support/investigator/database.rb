# Investigador de soporte · F6: la única puerta a la base.
#   Database.new(account).rows(table: 'messages', where: [{ 'column' => 'status', 'op' => 'eq', 'value' => 'failed' }], limit: 20)
#
# El modelo nunca escribe SQL: pide tabla, columnas y filtros del catálogo. Además, por si algo de eso fallara, en la base:
#   1. una vista TEMPORAL con solo las columnas permitidas y solo las filas de la empresa (el número va escrito en la vista);
#   2. la transacción pasa a solo lectura, con tiempo límite;
#   3. se cambia al rol ROLE, que no puede leer ninguna tabla real: solo esa vista;
#   4. siempre termina en ROLLBACK, que deshace la vista, el rol y los límites.
# La vista es temporal a propósito: una fija impediría que una migración quite o cambie una columna.
class Support::Investigator::Database
  ROLE = 'dali_investigador'.freeze
  VIEW = 'investigador_filas'.freeze
  TIMEOUT_MS = 5_000
  LOCK_TIMEOUT_MS = 1_000
  LIMIT = 50
  FILTERS_MAX = 8
  IN_MAX = 100
  COMPARE = { 'eq' => '=', 'not_eq' => '<>', 'gt' => '>', 'gte' => '>=', 'lt' => '<', 'lte' => '<=' }.freeze
  OPS = (COMPARE.keys + %w[in is_null not_null contains]).freeze

  class << self
    # Se corre una vez por instancia: rails support:investigator:setup
    def setup!
      connection.execute("CREATE ROLE #{ROLE} NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS") unless role?
      connection.execute("GRANT #{ROLE} TO CURRENT_USER") unless usable?
      problems
    end

    def role? = connection.select_value("SELECT 1 FROM pg_roles WHERE rolname = '#{ROLE}'").present?

    # Lo que haría inseguro al rol; vacío = listo.
    def problems
      return ['falta el rol de solo lectura'] unless role?

      row = connection.select_one("SELECT rolsuper, rolcanlogin, rolcreaterole, rolcreatedb, rolbypassrls FROM pg_roles WHERE rolname = '#{ROLE}'")
      found = row.select { |_, value| value }.keys.map { |name| "el rol tiene #{name}" }
      found << 'el rol pertenece a otro rol' if member_of_another?
      found + readable_tables.map { |table| "el rol puede leer #{table}" }
    end

    private

    def connection = ActiveRecord::Base.connection

    # ¿El usuario de la aplicación ya puede cambiarse a ese rol? Desde PostgreSQL 16 ser miembro no basta: es el permiso SET.
    def usable?
      kind = connection.database_version >= 160_000 ? 'SET' : 'MEMBER'
      connection.select_value("SELECT pg_has_role(current_user, '#{ROLE}', '#{kind}')")
    end

    def member_of_another?
      connection.select_value("SELECT 1 FROM pg_auth_members WHERE member = (SELECT oid FROM pg_roles WHERE rolname = '#{ROLE}') LIMIT 1").present?
    end

    # Sin contar las vistas que trae una extensión de PostgreSQL (estadísticas), que no son del sistema.
    def readable_tables
      connection.select_values(<<~SQL.squish)
        SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm') AND has_any_column_privilege('#{ROLE}', c.oid, 'SELECT')
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e') LIMIT 5
      SQL
    end
  end

  def initialize(account)
    @account_id = Integer(account.id)
  end

  def rows(table:, columns: nil, where: [], order: nil, limit: 20)
    entry = Support::Investigator::Catalog.fetch(table)
    picked = pick_columns(entry, columns)
    sql = "SELECT #{picked.map { |name| quote_column(name) }.join(', ')} FROM pg_temp.#{VIEW}#{conditions(entry, where)}#{ordering(entry, order)} " \
          "LIMIT #{limit.to_i.clamp(1, LIMIT)}"
    with_names(entry, read(entry, sql))
  end

  def count(table:, where: [], group_by: nil)
    entry = Support::Investigator::Catalog.fetch(table)
    filters = conditions(entry, where)
    return read(entry, "SELECT COUNT(*) AS total FROM pg_temp.#{VIEW}#{filters}") if group_by.blank?

    column = quote_column(allowed!(entry, group_by))
    with_names(entry,
               read(entry,
                    "SELECT #{column}, COUNT(*) AS total FROM pg_temp.#{VIEW}#{filters} GROUP BY #{column} ORDER BY total DESC LIMIT #{LIMIT}"))
  end

  private

  def connection = ActiveRecord::Base.connection
  def quote_column(name) = connection.quote_column_name(name)

  def read(entry, sql)
    raise Support::Investigator::NotReady, 'Falta preparar el rol de solo lectura (rails support:investigator:setup).' unless self.class.role?

    result = nil
    ActiveRecord::Base.transaction(requires_new: true) do
      lock_down(entry)
      result = connection.uncached { connection.select_all(sql) }.to_a
      raise ActiveRecord::Rollback
    end
    result
  rescue ActiveRecord::QueryCanceled, ActiveRecord::LockWaitTimeout
    raise Support::Investigator::Denied, 'La consulta tardó demasiado: agrega un filtro (por ejemplo una fecha o un id).'
  rescue ActiveRecord::StatementInvalid => e
    raise unless e.cause.is_a?(PG::DataException) || e.cause.is_a?(PG::UndefinedFunction)

    raise Support::Investigator::Denied, 'Un filtro no corresponde al tipo de su columna.'
  end

  def lock_down(entry)
    connection.execute(view_sql(entry))
    connection.execute("GRANT SELECT ON pg_temp.#{VIEW} TO #{ROLE}")
    connection.execute("SET LOCAL statement_timeout = #{TIMEOUT_MS}")
    connection.execute("SET LOCAL lock_timeout = #{LOCK_TIMEOUT_MS}")
    connection.execute('SET LOCAL transaction_read_only = on')
    connection.execute("SET LOCAL ROLE #{ROLE}")
  end

  def view_sql(entry)
    columns = entry.columns.map { |name| "t.#{quote_column(name)}" }.join(', ')
    "CREATE TEMPORARY VIEW #{VIEW} WITH (security_barrier) AS SELECT #{columns} FROM public.#{connection.quote_table_name(entry.name)} t " \
      "WHERE #{entry.scope.gsub(':account_id', @account_id.to_s)}"
  end

  def allowed!(entry, column)
    return column.to_s if entry.columns.include?(column.to_s)

    raise Support::Investigator::Denied, "La columna «#{column.to_s.first(60)}» no está permitida en #{entry.name}."
  end

  def pick_columns(entry, columns)
    names = Array(columns).compact_blank
    # El id siempre viene: es lo que se cita como evidencia.
    names.empty? ? entry.columns : (['id'] + names.map { |name| allowed!(entry, name) }).uniq
  end

  def conditions(entry, where)
    filters = Array.wrap(where)
    raise Support::Investigator::Denied, "Máximo #{FILTERS_MAX} filtros." if filters.size > FILTERS_MAX
    return '' if filters.empty?

    " WHERE #{filters.map { |filter| condition(entry, filter.to_h.stringify_keys) }.join(' AND ')}"
  end

  def condition(entry, filter)
    name = allowed!(entry, filter['column'])
    column = quote_column(name)
    value = filter['value']
    case filter['op']
    when *COMPARE.keys then "#{column} #{COMPARE[filter['op']]} #{literal(entry, name, value)}"
    when 'in' then "#{column} IN (#{list(entry, name, value)})"
    when 'is_null' then "#{column} IS NULL"
    when 'not_null' then "#{column} IS NOT NULL"
    when 'contains' then "#{column}::text ILIKE #{connection.quote("%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%")}"
    else raise Support::Investigator::Denied, "Filtro no permitido. Usa: #{OPS.join(', ')}."
    end
  end

  def list(entry, name, value)
    values = Array.wrap(value).first(IN_MAX)
    raise Support::Investigator::Denied, 'La lista del filtro está vacía.' if values.empty?

    values.map { |item| literal(entry, name, item) }.join(', ')
  end

  # Siempre como texto entre comillas: la base lo convierte al tipo de la columna o lo rechaza.
  def literal(entry, name, value)
    if value.nil? || value.is_a?(Hash) || value.is_a?(Array)
      raise Support::Investigator::Denied,
            'El valor de un filtro debe ser texto, número o sí/no.'
    end

    connection.quote((Support::Investigator::Catalog.enums(entry.name)[name]&.fetch(value.to_s, nil) || value).to_s)
  end

  def ordering(entry, order)
    text = order.presence || (entry.columns.include?('id') ? '-id' : nil)
    return '' unless text

    " ORDER BY #{quote_column(allowed!(entry, text.to_s.delete_prefix('-')))} #{text.to_s.start_with?('-') ? 'DESC' : 'ASC'} NULLS LAST"
  end

  def with_names(entry, rows)
    enums = Support::Investigator::Catalog.enums(entry.name).transform_values(&:invert)
    rows.map { |row| row.to_h { |name, value| [name, enums[name]&.fetch(value, nil) || value] } }
  end
end
