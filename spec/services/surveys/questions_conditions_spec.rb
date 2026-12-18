# frozen_string_literal: true

require 'rails_helper'

# 2026-12-18: hasta 25 preguntas y «solo si contestó …» en sí/no y opciones.
RSpec.describe Surveys::Questions do
  it 'acepta hasta 25 preguntas' do
    rows = (1..30).map { |n| { 'type' => 'open', 'text' => "P#{n}", 'key' => "p#{n}" } }

    expect(described_class.normalize(rows).size).to eq(25)
  end

  it 'condiciona por la respuesta de un sí/no o de una opción' do
    rows = described_class.normalize([
                                       { 'key' => 'ayudo', 'type' => 'yesno', 'text' => '¿Te ayudó?' },
                                       { 'key' => 'dudas', 'type' => 'open', 'text' => '¿Dudas?',
                                         'show_if' => { 'key' => 'ayudo', 'equals' => 'No' } },
                                       { 'key' => 'pago', 'type' => 'choice', 'text' => '¿Cómo pagas?', 'options' => %w[Mensual Anual] },
                                       { 'key' => 'por', 'type' => 'open', 'text' => '¿Por qué anual?',
                                         'show_if' => { 'key' => 'pago', 'equals' => 'anual' } }
                                     ])
    dudas = rows.find { |q| q['key'] == 'dudas' }
    por = rows.find { |q| q['key'] == 'por' }

    expect(dudas['show_if']).to eq('key' => 'ayudo', 'equals' => 'no')
    expect(por['show_if']).to eq('key' => 'pago', 'equals' => 'Anual')
    expect(described_class.asked?(dudas, { 'ayudo' => { 'value' => 'no' } })).to be(true)
    expect(described_class.asked?(dudas, { 'ayudo' => { 'value' => 'yes' } })).to be(false)
    expect(described_class.asked?(por, { 'pago' => { 'value' => 'Anual' } })).to be(true)
  end

  it 'la condición de calificación baja sigue igual' do
    rows = described_class.normalize([{ 'key' => 'nps', 'type' => 'nps', 'text' => '¿Nos recomiendas?' },
                                      { 'key' => 'por', 'type' => 'open', 'text' => '¿Qué falló?', 'show_if' => { 'key' => 'nps', 'below' => 7 } }])

    expect(rows.last['show_if']).to eq('key' => 'nps', 'below' => 7)
  end
end
