# CrmZeus S0.1 (2026-12-18) — la integración «Sistema administrativo (ERP)» no tiene nada que ver con Fuentes de
# conocimiento › Conexiones ERP: guarda su propia conexión en crm_settings.erp_connection (jsonb, contraseña cifrada como
# ExternalDbConnection). Se copia la que cada cuenta tenía elegida en Parámetros y se quita esa liga.
class MoveErpConnectionIntoCrmSettings < ActiveRecord::Migration[7.0]
  FIELDS = %w[erp_type engine host port database company_suffix username password].freeze
  ERP_TYPES = %w[generic sae microsip contpaq mybusiness].freeze # enteros de external_db_connections
  ENGINES = %w[firebird mssql].freeze

  def up
    add_column :crm_settings, :erp_connection, :jsonb
    copy_connections
    remove_reference :crm_settings, :external_db_connection, foreign_key: true, index: true
  end

  def down
    add_reference :crm_settings, :external_db_connection, foreign_key: { on_delete: :nullify }, index: true
    remove_column :crm_settings, :erp_connection
  end

  private

  # La contraseña va cifrada como en ExternalDbConnection («enc:…»); si allá estaba en texto plano, se cifra aquí.
  def encrypted(password)
    return password if password.blank? || password.start_with?('enc:')

    "enc:#{ExternalDbConnection.encryptor.encrypt_and_sign(password)}"
  end

  # Con SQL: los modelos pueden cambiar después.
  def copy_connections
    rows = select_all(<<~SQL.squish)
      SELECT s.id, c.erp_type, c.engine, c.host, c.port, c.database, c.company_suffix, c.username, c.password, c.options
      FROM crm_settings s INNER JOIN external_db_connections c ON c.id = s.external_db_connection_id
    SQL
    rows.each do |row|
      execute("UPDATE crm_settings SET erp_connection = #{quote(row_data(row).to_json)}::jsonb WHERE id = #{row['id'].to_i}")
    end
  end

  def row_data(row)
    options = row['options'].is_a?(String) ? JSON.parse(row['options']) : row['options'].to_h
    row.slice(*FIELDS).merge('erp_type' => ERP_TYPES[row['erp_type'].to_i], 'engine' => ENGINES[row['engine'].to_i],
                             'tds_version' => options['tds_version'], 'password' => encrypted(row['password']))
       .transform_values(&:presence).compact
  end
end
