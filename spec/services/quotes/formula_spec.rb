# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Quotes::Formula do
  def calc(text, values = {}) = described_class.parse(text).call(values)

  it 'calcula con las variables de la partida, × ÷, paréntesis y signos' do
    expect(calc('cantidad * precio', 'cantidad' => 3, 'precio' => 99.5)).to eq(BigDecimal('298.5'))
    expect(calc('CANTIDAD × precio ÷ 2', 'cantidad' => 4, 'precio' => 10)).to eq(20)
    expect(calc('-(2 + 3) * -2')).to eq(10)
    expect(calc('precio * (1 - descuento / 100)', 'precio' => 200, 'descuento' => 10)).to eq(180)
  end

  it 'tiene redondear, min, max, abs y si (con , o ;)' do
    expect(calc('redondear(10 / 3; 0)')).to eq(3)
    expect(calc('redondear(10 / 3)')).to eq(BigDecimal('3.33'))
    expect(calc('max(1, precio, 3) + min(2, 1) + abs(-2)', 'precio' => 7)).to eq(10)
    expect(calc('si(descuento > 0, importe - subtotal, 0)', 'descuento' => 10, 'importe' => 100, 'subtotal' => 90)).to eq(10)
    expect(calc('si(descuento <> 0, 1, 2)', 'descuento' => 0)).to eq(2)
  end

  it 'si divide entre cero da nil (el documento pone «—»)' do
    expect(calc('precio / costo', 'precio' => 5, 'costo' => 0)).to be_nil
  end

  it 'explica en español lo que está mal y no ejecuta nada que no conozca' do
    errors = ['cantidad * precio', 'cantidad * precioo', 'system(1)', '`ls`', 'cantidad *', '(1 + 2', '1 2',
              'redondear(1, 2, 3)', '', '1+' * 150, "#{'(' * 25}1#{')' * 25}"].map { |text| described_class.error(text) }
    expect(errors).to match([nil, /No conozco «precioo»/, /No conozco la función «system»/, /No entiendo/,
                             'La fórmula está incompleta.', 'Falta «)».', 'Sobra «2» al final.', /de 1 a 2 datos/,
                             'La fórmula está vacía.', /200 caracteres/, /paréntesis/])
  end
end
