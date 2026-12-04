# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 — cada ERP en su motor: Microsip solo Firebird; SAE los dos; CONTPAQi y MyBusiness POS solo SQL Server.
RSpec.describe ExternalDbConnection do
  let(:account) { create(:account) }

  def connection(erp_type, engine)
    account.external_db_connections.build(name: "#{erp_type}-#{engine}", erp_type: erp_type, engine: engine, host: 'erp.test',
                                          port: 3050, database: 'empresa')
  end

  it 'acepta solo el motor en que viene cada ERP' do
    valid = [%i[microsip firebird], %i[sae firebird], %i[sae mssql], %i[contpaq mssql], %i[mybusiness mssql], %i[generic firebird],
             %i[generic mssql]]
    expect(valid.map { |erp, engine| connection(erp, engine) }).to all(be_valid)

    invalid = connection(:contpaq, :firebird)
    expect(invalid).not_to be_valid
    expect(invalid.errors[:engine].join).to include('SQL Server')
    expect(connection(:mybusiness, :firebird)).not_to be_valid
    expect(connection(:microsip, :mssql).tap(&:validate).errors[:engine].join).to include('Firebird')
  end
end
