# frozen_string_literal: true

require 'rails_helper'

# Las variables de los textos de importes y moneda: {{total}}, {{total_letra}}, {{moneda}} y {{moneda_nombre}}.
RSpec.describe Quotes::DocumentVariables do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:quote) { Quotes::SampleQuote.example(account, user) }

  def text_of(quote, text)
    format = account.quote_formats.new(name: 'Variables', settings: { intro: { text: text } })
    Quotes::Document.new(quote, format: format).text('intro')
  end

  it 'el total y el total con letra salen igual que en el recuadro de Totales' do
    quote.currency = 'MXN'
    document = Quotes::Document.new(quote, format: account.quote_formats.new(name: 'x', settings: {}))
    total = document.totals[:total]
    expect(text_of(quote, 'Importe: {{total}} ({{total_letra}})'))
      .to eq("Importe: #{document.money(total)} (#{Quotes::AmountInWords.call(total, 'MXN')})")
    expect(text_of(quote, '{{total_letra}}')).to eq('SEIS MIL SEISCIENTOS CINCUENTA Y OCHO PESOS 40/100 M.N.')
  end

  it 'la moneda: la clave y el nombre del catálogo de Monedas (si no está ahí, la clave)' do
    quote.currency = 'MXN'
    expect(text_of(quote, '{{moneda}} · {{moneda_nombre}}')).to eq('MXN · MXN')

    CrmCurrency.create!(account: account, name: 'Peso mexicano', iso_code: 'MXN', symbol: '$', amount_in_words: 'PESOS/M.N.')
    expect(text_of(quote, '{{moneda}} · {{moneda_nombre}}')).to eq('MXN · Peso mexicano')
  end

  it 'el total con letra en una moneda que no conoce usa el texto del catálogo' do
    CrmCurrency.create!(account: account, name: 'Quetzal', iso_code: 'GTQ', symbol: 'Q', amount_in_words: 'QUETZALES/GTQ')
    quote.currency = 'GTQ'
    expect(text_of(quote, '{{total_letra}}')).to match(%r{\A[A-ZÁÉÍÓÚ ]+ QUETZALES \d{2}/100 GTQ\z})
    expect(Quotes::AmountInWords.call(5, 'XYZ')).to eq('CINCO XYZ 00/100 XYZ')
  end

  it 'el diseñador recibe las variables nuevas para sus botones' do
    expect(Quotes::Document::VARIABLES).to include('total', 'total_letra', 'moneda', 'moneda_nombre')
  end
end
