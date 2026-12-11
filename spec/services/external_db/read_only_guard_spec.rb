# frozen_string_literal: true

require 'rails_helper'

# Tablero de control (BI0) — seguridad del sistema administrativo: solo lectura, tope en la base y contraseña cifrada.
RSpec.describe ExternalDb::ReadOnlyGuard do
  it 'deja una consulta de lectura y rechaza lo que escribe o ejecuta' do
    expect { described_class.check!("SELECT CLAVE FROM CLIE01 WHERE NOMBRE = 'UPDATE; DROP'") }.not_to raise_error
    expect { described_class.check!('WITH t AS (SELECT 1 x) SELECT x FROM t;') }.not_to raise_error
    expect { described_class.check!('UPDATE CLIE01 SET X = 1') }.to raise_error(described_class::Blocked)
    expect { described_class.check!('SELECT 1; DELETE FROM CLIE01') }.to raise_error(described_class::Blocked)
    expect { described_class.check!('SELECT * INTO copia FROM CLIE01') }.to raise_error(described_class::Blocked)
    expect { described_class.check!('EXECUTE BLOCK AS BEGIN END') }.to raise_error(described_class::Blocked)
  end

  it 'pone el tope de renglones dentro de la consulta' do
    account = create(:account)
    fb = ExternalDbConnection.new(account: account, name: 'SAE', engine: :firebird, host: 'h', port: 3050, database: 'd')
    sql = ExternalDb::Adapters::Firebird.new(fb).limit_rows('SELECT DISTINCT a FROM t', 50)
    expect(sql).to eq('SELECT DISTINCT FIRST 50 a FROM t')

    ms = ExternalDbConnection.new(account: account, name: 'CQ', engine: :mssql, host: 'h', port: 1433, database: 'd')
    expect(ExternalDb::Adapters::Mssql.new(ms).limit_rows('select a from t', 10)).to eq('select TOP (10) a from t')
    expect(ExternalDb::Adapters::Mssql.new(ms).limit_rows('SELECT TOP 5 a FROM t', 10)).to eq('SELECT TOP 5 a FROM t')
  end

  it 'guarda la contraseña cifrada y la entrega descifrada; las de antes en claro se siguen leyendo' do
    account = create(:account)
    connection = ExternalDbConnection.create!(account: account, name: 'SAE', engine: :firebird, host: 'h', port: 3050,
                                              database: 'd', password: 'secreta')

    expect(connection.read_attribute(:password)).to start_with('enc:')
    expect(connection.reload.password).to eq('secreta')

    connection.update_column(:password, 'en-claro') # rubocop:disable Rails/SkipsModelValidations
    expect(connection.reload.password).to eq('en-claro')
    expect(connection.password_encrypted?).to be(false)
  end
end
