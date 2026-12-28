# frozen_string_literal: true

require 'rails_helper'

# Plan-Venta-Unidades U2 — «Atención a prospectos» › Unidades (Motor2::Skills::Units): busca en el Inventario de unidades
# con lo que aprendió Seminuevos Valera. OpenAI no se llama: las herramientas se llaman directo.
RSpec.describe Motor2::Skills::Units do
  let(:account) { create(:account) }
  let(:current) { {} } # el turno armado otra vez por answers!
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:settings) { { 'price_source' => 'units' } }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id], settings: settings },
                                user: admin).save
  end
  let(:tracking) do
    create(:contact_tracking, account: account, contact: contact, inbox: inbox, conversation: conversation, tracking_template: agent)
  end
  let(:state) { Motor2::State.new }
  let(:runner) { Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation, tracking: tracking) }
  let(:cars) { UnitType.create!(UnitSales::Presets.find('car').merge('account_id' => account.id)) }

  def unit(code, price, values, status: :available)
    InventoryUnit.create!(account: account, unit_type: cars, code: code, price: price, status: status, values: values)
  end

  def turn = current[:turn] || runner

  def tool(name, args = {}) = turn.send(:tool, name, args.stringify_keys)

  # El mensaje que sale con lo que encontró: lo que se nombra cuenta como dado (Motor2::Skills::OfferList).
  def tell(text) = turn.instance_variable_get(:@skills).find { |s| s.key == 'units' }.polish(text)

  def skill = Motor2::Skills.for(turn).find { |s| s.key == 'units' }

  # Cambia lo que contestó la empresa y arma el turno otra vez (la memoria se queda).
  def answers!(answers)
    agent.update!(motor2: agent.motor2.deep_merge('answers' => answers))
    current[:turn] = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation, tracking: tracking)
    current[:turn].instance_variable_set(:@skills, Motor2::Skills.for(current[:turn]))
  end

  before do
    unit('A1', 230_000, { brand: 'Kia', model: 'Forte', year: 2021, color: 'Gris plata', body: 'Sedán' })
    unit('A2', 150_000, { brand: 'VW', model: 'Jetta', year: 2018, color: 'Café arena', body: 'Sedán' })
    unit('A3', 310_000, { brand: 'Nissan', model: 'Frontier', year: 2022, color: 'Gris', body: 'Pick up' })
    unit('A4', 280_000, { brand: 'Toyota', model: 'Tacoma', year: 2019, color: 'Blanco', body: 'Pick up' }, status: :sold)
    runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
  end

  it 'con «En mi Inventario de unidades» trae la habilidad, sus herramientas y la línea de lo que vende' do
    expect(skill.tools.map { |t| t.dig(:function, :name) }).to eq(%w[buscar_unidades ver_mas_unidades ver_unidad])
    expect(Motor2::Config.new(agent.reload).function.prompt).to include('buscar_unidades', 'Autos')
  end

  it 'sin el módulo, o con otra fuente, no la trae (el agente sigue como siempre)' do
    agent.update!(motor2: agent.motor2.deep_merge('answers' => { 'price_source' => 'catalog' }))
    expect(Motor2::Skills.for(Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, conversation: conversation))
                          .map(&:key)).not_to include('units')
  end

  it 'busca exacto con sinónimos y solo disponibles; recuerda lo que ofreció' do
    result = tool('buscar_unidades', lo_que_busca: 'troca')
    expect(result[:unidades].pluck(:titulo)).to eq(['Nissan Frontier 2022 Gris'])
    expect(result[:nota]).to include('no digas que no hay')
    expect(skill.memory).to include('1. Nissan Frontier 2022 Gris')
  end

  it 'rangos y orden: del 2020 para arriba, el más barato' do
    result = tool('buscar_unidades', lo_que_busca: '', rangos: [{ campo: 'Año', desde: 2020 }], orden: 'cheapest')
    expect(result[:unidades].pluck(:clave)).to eq(%w[A1 A3])
  end

  it '«ver más» da las siguientes sin repetir y, al acabarse, lo dice' do
    answers!('offer_count' => '2')
    expect(tool('buscar_unidades', lo_que_busca: '', orden: 'cheapest')[:unidades].pluck(:clave)).to eq(%w[A2 A1])
    tell("VW Jetta 2018\nKia Forte 2021")
    expect(tool('ver_mas_unidades')[:unidades].pluck(:clave)).to eq(%w[A3])
    tell('Nissan Frontier 2022')
    expect(tool('ver_mas_unidades')[:nota]).to include('Ya le diste todas')
  end

  it 'si no hay exacto, lo más parecido diciendo qué cambió; lo vendido «ya no está disponible»' do
    result = tool('buscar_unidades', lo_que_busca: 'jetta', rangos: [{ campo: 'Año', desde: 2020 }])
    expect(result[:unidades].pluck(:clave)).to eq(%w[A2])
    expect(result[:nota]).to include('años cercanos')
    expect(tool('buscar_unidades', lo_que_busca: 'tacoma')[:nota]).to include('tacoma ya no está disponible')
  end

  # 2026-12-22: sin el exacto suelta una palabra a la vez (la más común), no todas: «jetta blanco» da el Jetta de otro color.
  it 'sin el exacto, suelta primero la palabra más común (el color) y se queda con el modelo' do
    unit('A5', 200_000, { brand: 'Mazda', model: '3', year: 2020, color: 'Blanco', body: 'Sedán' })
    unit('A6', 190_000, { brand: 'Kia', model: 'Rio', year: 2019, color: 'Blanco', body: 'Sedán' })
    result = tool('buscar_unidades', lo_que_busca: 'jetta blanco')
    expect(result[:unidades].pluck(:clave)).to eq(%w[A2])
    expect(result[:nota]).to include('sin «blanco»')
  end

  it 'la misma búsqueda otra vez, con unidades por dar, sigue con las siguientes (no repite la lista)' do
    answers!('offer_count' => '2')
    expect(tool('buscar_unidades', lo_que_busca: '', orden: 'cheapest')[:siguientes]).to include('ver_mas_unidades')
    tell("VW Jetta 2018\nKia Forte 2021")
    expect(tool('buscar_unidades', lo_que_busca: '', orden: 'cheapest')[:unidades].pluck(:clave)).to eq(%w[A3])
    tell('Nissan Frontier 2022')
    expect(tool('buscar_unidades', lo_que_busca: '', orden: 'cheapest')[:unidades].pluck(:clave)).to eq(%w[A2 A1])
  end

  it 'reglas: no arrastrar lo de antes ni sacar una unidad que no pidió; «ver todo» es todo el inventario' do
    expect(skill.instructions).to include('no arrastres el color', 'ofrecerla no es que le interese', 'ÚLTIMA lista')
    expect(Motor2::Skills::UnitsAsk.wants_all?('si quiero ver todo')).to be(true)
    expect(Motor2::Skills::UnitsAsk.wants_all?('muéstrame todo el color')).to be(false)
  end

  it 'ver_unidad no saca una unidad que el cliente no pidió; si la señala o la nombró, sí' do
    tool('buscar_unidades', lo_que_busca: 'sedán')
    skill_for = ->(said) { skill.tap { |s| s.prepare(said.map { |t| { role: 'user', content: t } }) } }
    expect(skill_for.call(['¿qué sedanes tienes?', '¿y tienen financiamiento?']).send(:call, 'ver_unidad', { 'numero' => 2 }))
      .to include(nota: Motor2::Skills::UnitsNotes::UNREQUESTED)
    expect(skill_for.call(['¿qué sedanes tienes?', 'dame más info de la segunda']).send(:call, 'ver_unidad', { 'numero' => 2 }))
      .to have_key(:unidad)
    list = { role: 'assistant', content: skill.memory }
    late = skill.tap do |s|
      s.prepare([{ role: 'user', content: 'hola' }, { role: 'assistant', content: 'Opciones de pago: 1) Caja 2) Banco' },
                 { role: 'user', content: 'info de la segunda' }])
    end
    expect(late.send(:call, 'ver_unidad', { 'numero' => 2 })).to include(nota: Motor2::Skills::UnitsNotes::UNREQUESTED)
    expect(skill.tap { |s| s.prepare([list, { role: 'user', content: 'info de la segunda' }]) }.send(:call, 'ver_unidad', { 'numero' => 2 }))
      .to have_key(:unidad)
    jetta = skill.memory.lines.find { |l| l.include?('Jetta') }.to_i
    expect(skill_for.call(['me gusta el jetta', '¿tiene aire?']).send(:call, 'ver_unidad', { 'numero' => jetta })).to have_key(:unidad)
  end

  it 'con «no hay → asesor» no ofrece otras' do
    answers!('no_match' => 'advisor')
    result = tool('buscar_unidades', lo_que_busca: 'kia', precio_max: 100_000)
    expect(result[:unidades]).to be_empty
    expect(result[:nota]).to include('pasar_a_humano')
  end

  it '«los precios los da un asesor»: no regresa el precio' do
    answers!('price_mode' => 'advisor')
    row = tool('buscar_unidades', lo_que_busca: 'kia')[:unidades].first
    expect(row).not_to have_key(:precio)
    expect(skill.instructions).to include('los precios los da un asesor')
  end

  it 'ver_unidad da la ficha completa; si ya se vendió, lo dice' do
    tool('buscar_unidades', lo_que_busca: 'kia')
    expect(tool('ver_unidad', numero: 1)[:unidad][:datos]).to include('Color: Gris plata')
    InventoryUnit.find_by(code: 'A1').update!(status: :sold)
    expect(tool('ver_unidad', numero: 1)[:nota]).to include('ya no está disponible')
    expect(skill.memory).to include('YA NO ESTÁ DISPONIBLE')
  end

  it 'la cita «visita de la unidad» se llama como la del tipo' do
    agent.update!(motor2: agent.motor2.deep_merge('answers' => { 'objective' => 'appointment', 'appointment_kind' => 'unidad' }))
    appointments = Motor2::Config.new(agent.reload).function.skills['appointments']
    expect(appointments).to include('kind' => 'visita')
    expect(appointments['label']).to start_with('prueba de manejo')
  end

  def note_for(text) = skill.tap { |s| s.prepare([{ role: 'user', content: text }]) }.turn_note

  # 2026-12-15 (Seminuevos Valera): el rango completo, «todo el inventario» y el catálogo en general.
  it '«entre 100 y 200 mil» busca con mínimo y máximo (antes solo el tope)' do
    expect(note_for('busco algo entre 100 y 200 mil')).to include('precio_min 100000 y precio_max 200000')
    rows = tool('buscar_unidades', precio_min: 200_000, precio_max: 300_000)[:unidades]
    expect(rows.pluck(:titulo).join).not_to include('Jetta')
  end

  it 'el color de antes no se arrastra al filtrar por precio; lo demás sí, y si le preguntaron su presupuesto también' do
    search = lambda do |said, words, before = 'Tenemos estos blancos.'|
      units = turn.instance_variable_get(:@skills).find { |s| s.key == 'units' }
      units.prepare([{ role: 'assistant', content: before }, { role: 'user', content: said }])
      units.send(:drops_color?) ? units.send(:without_old_color, { 'lo_que_busca' => words })['lo_que_busca'] : words
    end
    expect(search.call('¿alguna entre 150 y 200 mil?', 'jetta blanco')).to eq('jetta')
    expect(search.call('¿alguna blanca de menos de 200 mil?', 'blanco')).to eq('blanco')
    expect(search.call('200 mil', 'jetta gris', '¿Cuál es tu presupuesto?')).to eq('jetta gris')
    expect(search.call('¿y en gris?', 'jetta gris')).to eq('jetta gris')
  end

  it '«mándame todo el inventario»: la lista completa en renglones cortos, sin fotos' do
    expect(note_for('mándame todo el inventario')).to include('todas: true')
    rows = tool('buscar_unidades', todas: true)[:unidades]
    expect(rows.size).to eq(3)
    expect(rows.first.keys).to all(be_in(%i[numero titulo precio moneda]))
    expect(Motor2::Skills::UnitsAsk.price_range('entre 2018 y 2020')).to be_nil
  end

  it 'si pide el catálogo o fotos en general, primero lo que la empresa dejó en sus respuestas' do
    expect(note_for('¿tienen catálogo?')).to include('buscar_en_fuentes')
    expect(note_for('¿y fotos del segundo?')).not_to include('buscar_en_fuentes')
  end
end
