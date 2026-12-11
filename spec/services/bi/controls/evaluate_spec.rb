# frozen_string_literal: true

require 'rails_helper'

# Tablero de control — el semáforo de un indicador.
RSpec.describe Bi::Controls::Evaluate do
  let(:sales) { Bi::Catalog.find('sales.won_amount') }
  let(:stale) { Bi::Catalog.find('pipeline.stale_deals') }

  def color(control, result, metric = sales) = described_class.new(control, result, metric: metric).call

  it 'sin control es informativo' do
    expect(color(nil, { 'value' => 5 })[:color]).to eq('gray')
  end

  it 'contra la meta, a la altura del periodo' do
    control = { 'mode' => 'goal', 'goal' => { 'source' => 'fixed', 'value' => 100 }, 'pace' => true }

    expect(color(control, { 'value' => 48, 'elapsed_percent' => 50 })[:color]).to eq('green') # 96 %
    expect(color(control, { 'value' => 40, 'elapsed_percent' => 50 })[:color]).to eq('yellow') # 80 %
    expect(color(control, { 'value' => 30, 'elapsed_percent' => 50 })[:color]).to eq('red') # 60 %
  end

  it 'la meta del presupuesto viene en el resultado; sin presupuesto no hay meta' do
    control = { 'mode' => 'goal', 'goal' => { 'source' => 'budget' } }

    expect(color(control, { 'value' => 95, 'goal' => 100 })[:color]).to eq('green')
    expect(color(control, { 'value' => 95, 'goal' => nil })).to include(color: 'gray', reason: I18n.t('bi.reasons.no_goal'))
  end

  it 'si bajar es bueno, la meta es un tope' do
    control = { 'mode' => 'goal', 'goal' => { 'source' => 'fixed', 'value' => 5 } }

    expect(color(control, { 'value' => 3 }, stale)[:color]).to eq('green')
    expect(color(control, { 'value' => 5 }, stale)[:color]).to eq('yellow') # llegó al tope
    expect(color(control, { 'value' => 6 }, stale)[:color]).to eq('red')
    expect(color({ 'mode' => 'goal', 'goal' => { 'source' => 'fixed', 'value' => 0 } }, { 'value' => 0 }, stale)[:color]).to eq('green')
  end

  it 'sin meta: contra el periodo anterior y la tendencia' do
    past = { 'mode' => 'vs_previous', 'drop' => { 'yellow' => 10, 'red' => 20 } }
    expect(color(past, { 'value' => 85, 'compare' => { 'change_pct' => -15 } })[:color]).to eq('yellow')
    expect(color(past, { 'value' => 70, 'compare' => { 'change_pct' => -30 } })[:color]).to eq('red')
    expect(color(past, { 'value' => 70, 'compare' => { 'change_pct' => nil } })[:color]).to eq('gray')

    series = [50, 40, 30, 20, 99].map { |v| { 'value' => v } }
    expect(color({ 'mode' => 'trend' }, { 'value' => 99, 'series' => series })[:color]).to eq('red')
  end

  it 'la meta sugerida es el promedio de los periodos completos' do
    series = [10, 20, 30, 999].map { |v| { 'value' => v } }
    expect(Bi::Controls::SuggestedGoal.from_series(series)).to eq(20.0)
    expect(Bi::Controls::SuggestedGoal.from_series([{ 'value' => 1 }, { 'value' => 2 }])).to be_nil
    mostly_zero = Array.new(11) { { 'value' => 0 } } + [{ 'value' => 1 }, { 'value' => 5 }]
    expect(Bi::Controls::SuggestedGoal.from_series(mostly_zero)).to be_nil
    counts = [{ 'value' => 2 }, { 'value' => 3 }, { 'value' => 3 }, { 'value' => 9 }]
    expect(Bi::Controls::SuggestedGoal.from_series(counts, Bi::Catalog.find('tasks.overdue'))).to eq(3.0)
  end
end
