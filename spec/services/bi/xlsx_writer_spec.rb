# frozen_string_literal: true

require 'rails_helper'

# Tablero de control — «Exportar a Excel» sin gemas: lo que escribe lo lee el lector de Cobranza.
RSpec.describe Bi::XlsxWriter do
  it 'escribe un .xlsx que se puede leer' do
    data = described_class.new.sheet('Tablero', [%w[Indicador Valor], ['Ventas «mes»', 1200.5], ['Cartera & más', nil]]).to_s

    expect(data[0, 2]).to eq('PK')
    rows = Receivables::XlsxReader.rows(data)
    expect(rows.first).to eq(%w[Indicador Valor])
    expect(rows.second.first).to eq('Ventas «mes»')
    expect(rows.second.second.to_f).to eq(1200.5)
  end
end
