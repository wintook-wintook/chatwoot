# frozen_string_literal: true

require 'rails_helper'

# Hoja en modo «Datos» (2026-12-15, Seminuevos Valera): «autos entre 100 y 200 mil» la hoja lo contaba («7») en vez de
# enlistarlos, y la lista se cortaba a 1,500 caracteres. OpenAI no se llama: se simula SheetQueryService.
RSpec.describe Motor2::Search do
  let(:account) { create(:account) }
  let(:source) { KnowledgeSource.create!(account: account, name: 'Autos', source_type: 'google_sheet', config: { 'sheet_mode' => 'data' }) }
  let(:entry) { described_class::Source.new(key: "google_sheet:#{source.id}", name: 'Autos', kind: 'google_sheet', record: source) }
  let(:search) { described_class.new(account, []) }
  let(:list) { (1..7).map { |n| "#{n}. MARCA: Nissan · MODELO: Versa #{n} · PRECIO: 145000" }.join("\n") }

  def answer_for(question) = search.send(:exact_sheet, entry, question).first[:informacion]

  it 'si la hoja solo contó y no preguntó cuántos, pide la lista' do
    allow(SheetQueryService).to receive(:new) { |_s, q, _a| instance_double(SheetQueryService, perform: q.start_with?('Lista de:') ? list : '7') }
    expect(answer_for('autos entre 100 mil y 200 mil')).to include('7 coinciden', '7. MARCA: Nissan')
    expect(answer_for('¿cuántos autos tienen?')).to eq('Resultado exacto de la hoja: 7')
  end

  it 'una lista larga cabe; si no, se corta en una fila completa y avisa que hay más' do
    long = (1..200).map { |n| "#{n}. MARCA: Nissan · MODELO: Versa #{n} · PRECIO: 145000" }.join("\n")
    allow(SheetQueryService).to receive(:new).and_return(instance_double(SheetQueryService, perform: long))
    text = answer_for('todo el inventario')
    expect(text.size).to be <= described_class::MAX_SHEET_CHARS + 120
    expect(text).to include('hay más filas')
    expect(text.lines[-2]).to match(/PRECIO: 145000\n\z/)
  end
end
