# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UsageRules::Catalog do
  it 'de entrada van prendidas las 5 de la primera etapa' do
    on = described_class.effective({}).select { |_k, v| v['on'] }.keys
    expect(on).to contain_exactly('next_step', 'follow_up_agent', 'close_date', 'overdue_tasks', 'unreported_meetings')
  end

  it 'guarda solo lo que difiere de fábrica, en su rango y sin reglas desconocidas' do
    saved = described_class.normalize(
      'next_step' => { 'on' => 'false' }, 'overdue_tasks' => { 'on' => true, 'value' => '1' },
      'unreported_meetings' => { 'value' => 999 }, 'inventada' => { 'on' => true }
    )
    expect(saved).to eq('next_step' => { 'on' => false }, 'unreported_meetings' => { 'value' => 168 })
  end

  it 'lo guardado va encima de lo de fábrica' do
    rules = described_class.effective('stale_opportunities' => { 'on' => true, 'value' => 30 })
    expect(rules['stale_opportunities']).to eq('on' => true, 'value' => 30)
    expect(rules['next_step']).to eq('on' => true, 'value' => nil)
  end
end
