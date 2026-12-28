# frozen_string_literal: true

require 'rails_helper'

# Las opciones por páginas (Motor2::Skills::OfferList), iguales para el Inventario de unidades y el Catálogo de productos y
# servicios: solo cuenta lo que salió en el mensaje, la lista larga la escribe el código y siempre dice cuántas quedan.
RSpec.describe Motor2::Skills::OfferList do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:state) { Motor2::State.new }

  def agent(settings)
    account.tracking_templates.first ||
      Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id],
                                             settings: settings }, user: admin).save
  end

  # Un turno nuevo, con la memoria de los anteriores.
  def new_turn(said = 'hola')
    Motor2::Runner.new(Motor2::Config.new(account.tracking_templates.first), state: state, conversation: conversation).tap do |turn|
      skills = Motor2::Skills.for(turn)
      turn.instance_variable_set(:@skills, skills)
      turn.instance_variable_set(:@last_customer, said)
      skills.find { |s| s.key == 'units' }&.prepare([{ role: 'user', content: said }])
    end
  end

  def skill(turn, key) = turn.instance_variable_get(:@skills).find { |s| s.key == key }

  describe 'Inventario de unidades (terrenos)' do
    before do
      lots = UnitType.create!(UnitSales::Presets.find('lot').merge('account_id' => account.id))
      (1..27).each do |n|
        InventoryUnit.create!(account: account, unit_type: lots, code: "L#{n}", price: 100_000 + n,
                              values: { development: 'LAS PALMAS', block: '3', lot: n.to_s, area: 160 })
      end
      agent('price_source' => 'units', 'offer_count' => '10', 'question_list' => ['¿Para cuándo lo necesitas?'])
    end

    def search(turn, args = { 'lo_que_busca' => '' }) = turn.send(:tool, 'buscar_unidades', args)

    def lots_in(text) = text.scan(/Lote (\d+)/).flatten.map(&:to_i)

    it 'guarda 10 o 20 y la lista la escribe el código, completa, con su precio y sin fotos' do
      turn = new_turn
      expect(search(turn)[:nota]).to include('[LISTA]')
      text = skill(turn, 'units').polish("Estos son los terrenos que tenemos:\n[LISTA]\n¿Te interesa alguno?")
      expect(lots_in(text).size).to eq(10)
      expect(text).to include('• Las Palmas Mz 3 Lote 27', '$100,027').and end_with('Tengo otras 17 opciones, ¿quieres verlas?')
      expect(text.scan('?').size).to eq(1)
      expect(turn.attachments).to be_empty
    end

    it 'página por página salen las 27, sin saltarse ni repetir ninguna' do
      seen = []
      text = ''
      3.times do |i|
        turn = new_turn
        i.zero? ? search(turn) : turn.send(:tool, 'ver_mas_unidades', {})
        seen += lots_in(text = skill(turn, 'units').polish("Aquí van:\n[LISTA]"))
      end
      expect(seen).to match_array(1..27)
      expect(text).not_to include('Tengo otra')
      expect(new_turn.send(:tool, 'ver_mas_unidades', {})[:nota]).to include('Ya le diste todas')
    end

    it 'si la respuesta terminó hablando de otra cosa, no cuentan como dadas' do
      turn = new_turn
      search(turn)
      expect(skill(turn, 'units').polish('Con gusto te explico el financiamiento.')).to eq('Con gusto te explico el financiamiento.')
      expect(state['unidades']).to be_empty
      expect(search(new_turn)[:unidades].first[:titulo]).to include('Lote 27')
    end

    it 'si el modelo escribió solo algunas, las demás salen en la siguiente' do
      turn = new_turn
      search(turn)
      text = skill(turn, 'units').polish("Tenemos:\n- Las Palmas Mz 3 Lote 27 160 m²\n- Las Palmas Mz 3 Lote 26 160 m²")
      expect(text).to include('Tengo otras 25 opciones')
      expect(new_turn.send(:tool, 'ver_mas_unidades', {})[:unidades].first[:titulo]).to include('Lote 25')
    end

    it 'repetir la búsqueda en el mismo turno (una revisión la pidió otra vez) no se salta una página' do
      turn = new_turn
      first = search(turn)
      expect(search(turn)).to eq(first)
      expect(turn.send(:tool, 'ver_mas_unidades', {})[:unidades].size).to eq(10)
    end

    it 'si toca una pregunta de la empresa, esa se queda y lo que falta va antes' do
      turn = new_turn
      search(turn)
      text = skill(turn, 'units').polish("Mira:\n[LISTA]\n¿Para cuándo lo necesitas?")
      expect(text).to include('Tengo otras 17 opciones por si quieres ver más.').and end_with('¿Para cuándo lo necesitas?')
    end

    it 'sin búsqueda en el turno el mensaje queda igual, y la marca nunca llega al cliente' do
      expect(skill(new_turn, 'units').polish('Hola, ¿qué buscas?')).to eq('Hola, ¿qué buscas?')
      expect(skill(new_turn, 'units').polish("Mira:\n[LISTA]")).to eq('Mira:')
    end

    it 'una plática de antes (solo guardaba cuántas) sigue sin repetir' do
      ids = InventoryUnit.order(id: :desc).limit(10).pluck(:id)
      state['unidades'] = ids.map { |id| { 'id' => id, 'titulo' => 'x' } }
      state['unidades_busqueda'] = { 'args' => { 'lo_que_busca' => '' }, 'shown' => 10, 'total' => 27 }
      expect(new_turn.send(:tool, 'ver_mas_unidades', {})[:unidades].first[:titulo]).to include('Lote 17')
    end
  end

  describe 'si no hay lo que pide' do
    before do
      homes = UnitType.create!(UnitSales::Presets.find('property').merge('account_id' => account.id))
      InventoryUnit.create!(account: account, unit_type: homes, code: 'C1', price: 900_000, values: { kind: 'Casa', neighborhood: 'Centro' })
    end

    def note(no_match, words)
      template = agent('price_source' => 'units')
      template.update!(motor2: template.motor2.deep_merge('answers' => { 'no_match' => no_match }))
      new_turn.send(:tool, 'buscar_unidades', { 'lo_que_busca' => words })
    end

    it 'lo parecido, lo parecido y preguntar, o solo preguntar' do
      expect(note('similar', 'casa Chapalita')).to include(unidades: [a_hash_including(clave: 'C1')], nota: include('no hay chapalita'))
      expect(note('similar_ask', 'casa Chapalita')).to include(unidades: [a_hash_including(clave: 'C1')], nota: include('si alguna le sirve'))
      expect(note('ask', 'casa Chapalita')).to include(unidades: [], no_hay: ['chapalita'], nota: include('Por ahora no tenemos'))
    end

    it 'nunca pide decir «no tenemos exactos»' do
      expect(note('similar', 'casa Chapalita')[:nota]).not_to include('dile que no hay exacto')
    end
  end

  describe 'Catálogo de productos y servicios (una estética)' do
    before do
      ['Corte de dama', 'Corte de caballero', 'Corte de niño', 'Manicure', 'Pedicure', 'Tinte', 'Peinado', 'Maquillaje'].each_with_index do |name, i|
        account.catalog_items.create!(name: name, kind: :service, price: 100 * (i + 1), active: true)
      end
    end

    def recommend(turn, args) = turn.send(:tool, 'recomendar', args)

    it 'con cuántas elegidas: dice cuántas quedan y «ver más» da las siguientes' do
      agent('price_source' => 'catalog', 'offer_count' => '2', 'question_list' => ['¿Para cuándo lo necesitas?'])
      turn = new_turn
      expect(recommend(turn, 'lo_que_busca' => 'corte')[:opciones].pluck(:nombre)).to eq(['Corte de niño', 'Corte de caballero'])
      text = skill(turn, 'recommend').polish("Tenemos:\n- Corte de niño, $300\n- Corte de caballero, $200\n¿Cuál te gusta?")
      expect(text).to end_with('Tengo otra opción, ¿quieres verla?')
      expect(recommend(new_turn, 'lo_que_busca' => 'corte')[:opciones].pluck(:nombre)).to eq(['Corte de dama'])
    end

    it 'con 20 y «todo lo que ofrecen», la lista completa' do
      agent('price_source' => 'catalog', 'offer_count' => '20')
      turn = new_turn
      recommend(turn, 'lo_que_busca' => '', 'todas' => true)
      text = skill(turn, 'recommend').polish("Estos son nuestros servicios:\n[LISTA]")
      expect(text.lines.grep(/•/).size).to eq(8)
      expect(text).to include('• Corte de dama, $100')
    end

    it 'sin elegir cuántas, igual que siempre: 3, se anotan al ofrecerlas y no agrega nada al mensaje' do
      agent('price_source' => 'catalog')
      turn = new_turn
      expect(recommend(turn, 'lo_que_busca' => 'corte').keys).to eq([:opciones])
      expect(state['recomendados'].size).to eq(3)
      expect(skill(turn, 'recommend').polish('Tenemos corte de dama.')).to eq('Tenemos corte de dama.')
    end

    it 'si no hay, «dice que no hay y pregunta» no ofrece otra cosa' do
      agent('price_source' => 'catalog', 'offer_count' => '5', 'no_match' => 'ask')
      expect(recommend(new_turn, 'lo_que_busca' => 'masaje')).to include(opciones: [], nota: include('Por ahora no tenemos'))
    end
  end

  # Pláticas reales de la revisión (2026-12-24).
  it 'reconoce una con la palabra mal capturada que el modelo corrigió, sin confundirla con otra' do
    options = [{ id: 1, title: 'VOLKSWAGEN JETTA 2017 GRIS AUTIMATICO' }, { id: 2, title: 'VOLKSWAGEN JETTA 2019 GRIS PLATA Automática' }]
    both = "• VOLKSWAGEN JETTA 2017 gris automático, $209,800\n• VOLKSWAGEN JETTA 2019 gris plata automático"
    expect(Motor2::Skills::OfferedTitles.in(both, options)).to eq([1, 2])
    expect(Motor2::Skills::OfferedTitles.in('• Jetta 2019 gris plata', options)).to eq([2])
    rio = [{ id: 1, title: 'KIA RIO 2019 BLANCO AUTOMATICO' }, { id: 2, title: 'AUDI Q3 2019 BLANCO AUTOMATICO' }]
    expect(Motor2::Skills::OfferedTitles.in('Audi Q3 2019 blanco automático', rio)).to eq([2])
  end

  it '«sí» a «¿quieres verlas?» es seguir con la lista; a otra pregunta, no' do
    list = Motor2::Skills::Units.allocate
    more = ->(reply, said) { list.send(:wants_more?, reply, said) }
    expect(more.call('… Tengo otras 7 opciones, ¿quieres verlas?', 'Si')).to be(true)
    expect(more.call('… Tengo otra opción, ¿quieres verla?', 'mándame más')).to be(true)
    expect(more.call('… Tengo otras 7 opciones, ¿quieres verlas?', '¿dónde están ubicados?')).to be(false)
    expect(more.call('¿Qué día nos visitas?', 'sí')).to be(false)
  end

  it 'al ofrecer ver más queda una sola pregunta, y la frase que conecta va junto a la de la empresa' do
    list = Motor2::Skills::Units.allocate
    text = "Hay estas:\n\n• Uno\n• Dos\n\n¿Quieres fotos? También, ¿me das tu nombre?"
    expect(list.send(:without_own_questions, text)).to eq("Hay estas:\n\n• Uno\n• Dos")
    joined = list.send(:before_question, "• Uno\n\nPara avanzar, solo me falta una pregunta.\n\n¿Qué día?", 'Tengo otras 2.', '¿Qué día?')
    expect(joined).to eq("• Uno\n\nTengo otras 2.\n\nPara avanzar, solo me falta una pregunta.\n\n¿Qué día?")
  end
end
