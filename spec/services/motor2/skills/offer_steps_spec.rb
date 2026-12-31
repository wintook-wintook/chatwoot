# frozen_string_literal: true

require 'rails_helper'

# «Precio y ofertas paso a paso» por ficha (Motor2::Skills::OfferSteps). OpenAI no se llama.
RSpec.describe Motor2::Skills::OfferSteps do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:labels) { 'Precio normal, Primera beca, Segunda beca' }
  let(:template) { agent('offer_steps' => labels) }
  let(:state) { Motor2::State.new }

  def agent(settings)
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: "Agente #{SecureRandom.hex(3)}", enabled: false, inbox_ids: [],
                                           settings: { 'welcome' => '', 'question_list' => ['¿Qué buscas?'] }.merge(settings) }, user: admin).save
  end

  def sheet(title, code)
    account.canned_responses.create!(short_code: title, content: <<~TEXT)
      COSTOS Y BECAS

      * Precio normal por materia: $3,221.00

      * Primera beca: 38% toda la carrera, paga $ 1,990.00 por materia, cupón: l06011
        {{#{code}beca1}}

      * Segunda beca: 52% los 3 primeros, paga $ 1,540.00 por materia y 38% el resto, pagando $ 1,990.00, cupón: l06022
        {{#{code}beca2}}

      * Última beca: NO HAY

      * Costo de inscripción: $0.00

      * Liga para inscribirse: https://escuela.mx/#{code}/
    TEXT
  end

  def history(*lines) = lines.each_with_index.map { |text, i| { role: i.even? ? 'user' : 'assistant', content: text } }

  def turn(*lines, from: template, mode: :reply)
    runner = Motor2::Runner.new(Motor2::Config.new(from), state: state, history: history(*lines), mode: mode)
    skills = Motor2::Skills.for(runner)
    runner.instance_variable_set(:@skills, skills)
    skills.each { |s| s.prepare(history(*lines)) }
    runner
  end

  def steps(runner) = runner.find_skill('offer_steps')

  def found(title)
    [{ fuente: 'Respuestas predefinidas', tipo: 'canned',
       resultados: [{ codigo: title, informacion: account.canned_responses.find_by(short_code: title).content }] }]
  end

  def seen(runner, title) = steps(runner).filter(found(title)).first[:resultados].first[:informacion]

  before do
    { 'Licenciatura en Derecho' => 'de', 'Licenciatura en Psicología' => 'ps', 'Licenciatura en Administración' => 'ad',
      'Maestría en Administración de Negocios' => 'ma', 'Maestría en Educación' => 'me',
      'Licenciatura en Ciencias de la Educación' => 'ce' }.each { |title, code| sheet(title, code) }
    account.canned_responses.create!(short_code: 'Horario', content: 'Precio normal: no aplica. Abrimos de 8 a 16.')
  end

  it 'apagada (de fábrica) no existe: el agente ve la ficha completa y las mismas herramientas', :aggregate_failures do
    runner = turn('¿Cuánto cuesta Derecho?', from: agent({}))
    expect(steps(runner)).to be_nil
    expect(runner.send(:tool_definitions).to_s).not_to include('siguiente_oferta_de_precio')
    allow(runner.find_skill('knowledge')).to receive(:search).and_return(instance_double(Motor2::Search, call: found('Licenciatura en Derecho')))
    expect(runner.find_skill('knowledge').send(:staged, 'costo').to_s).to include('Segunda beca', '{{debeca2}}')
  end

  it 'primero solo el precio: las becas, sus montos e imágenes no se le enseñan', :aggregate_failures do
    text = seen(turn('¿Cuánto cuesta Derecho?'), 'Licenciatura en Derecho')
    expect(text).to include('$3,221.00', 'Costo de inscripción', 'https://escuela.mx/de/')
    expect(text).not_to match(/Primera beca|Segunda beca|Última beca|1,990|1,540|\{\{/)
  end

  it 'Derecho completo, cambia a Psicología y regresa: cada carrera lleva su cuenta', :aggregate_failures do
    runner = turn('¿Cuánto cuesta la licenciatura en Derecho?')
    seen(runner, 'Licenciatura en Derecho')
    steps(runner).polish('El precio es de $3,221 por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 1)

    runner = turn('¿Cuánto cuesta Derecho?', '$3,221', 'Está caro')
    expect(steps(runner).turn_note).to include('Primera beca: 38%', 'l06011', 'https://escuela.mx/de/')
    expect(steps(runner).turn_note).not_to include('1,540')
    steps(runner).polish('Primera beca: 38%, paga $1,990.00 por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 2)

    runner = turn('Está caro', '$1,990', '¿No hay otra beca más?')
    steps(runner).polish('Segunda beca: paga $1,540 los primeros 3.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 3)
    expect(steps(turn('x', '$1,540', 'Sigue caro')).turn_note).to include('YA LE DISTE TODAS')

    runner = turn('Sigue caro', 'Es la mejor opción', '¿Y Psicología cuánto cuesta?')
    expect(seen(runner, 'Licenciatura en Psicología')).not_to include('1,990')
    steps(runner).polish('Psicología cuesta $3,221 por materia.')
    note = steps(turn('¿Y Psicología?', '$3,221', '¿No tiene algo más barato?')).turn_note
    expect(note).to include('Licenciatura en Psicología', 'Primera beca', 'https://escuela.mx/ps/')
    expect(steps(turn('x', 'y', '¿Y en Derecho no hay más descuentos?')).turn_note).to include('TODAS LAS OFERTAS de «Licenciatura en Derecho»')
  end

  it 'la imagen va solo con su beca y una vez que salió en el mensaje', :aggregate_failures do
    state['offer_steps'] = { 'Licenciatura en Derecho' => 1 }
    state['offer_now'] = 'Licenciatura en Derecho'
    runner = turn('¿Cuánto?', '$3,221', 'Está muy caro')
    allow(runner).to receive(:attach)
    steps(runner).polish('Entiendo, el precio es de $3,221.')
    expect(runner).not_to have_received(:attach)
    expect(state['offer_steps']['Licenciatura en Derecho']).to eq(1)

    expect(steps(runner).polish("Paga $1,990.00 por materia.\n[envío imagen de la beca]")).to eq("Paga $1,990.00 por materia.\nhttps://escuela.mx/de/")
    expect(runner).to have_received(:attach).with('debeca1').once
  end

  it 'si adelanta, anuncia o no da la que toca, lo detecta y lo corrige', :aggregate_failures do
    price = steps(turn('¿Cuánto cuesta Derecho?'))
    expect(price.problem('El precio normal es de $3,221.')).to be_nil
    expect(price.problem('Cuesta $3,221. Contamos con becas de hasta 52%.')).to be_present
    expect(price.corrected('Cuesta $3,221 por materia. Contamos con becas de hasta 52%. ¿Le interesa?'))
      .to eq('Cuesta $3,221 por materia. ¿Le interesa?')
    expect(price.corrected('Hay una beca de $1,990.')).to include('$3,221.00')

    state['offer_steps'] = { 'Licenciatura en Derecho' => 1 }
    objection = steps(turn('¿Cuánto?', '$3,221', 'Está caro'))
    expect(objection.problem('Primera beca: paga $1,990. Segunda beca: $1,540.')).to be_present
    expect(objection.corrected('Primera beca: paga $1,990. Segunda beca: $1,540.')).to eq('Primera beca: paga $1,990.')
    expect(objection.corrected('Entiendo.')).to include('Entiendo.', 'Primera beca: 38%', 'https://escuela.mx/de/')
  end

  it 'el modelo no puede pedir la siguiente por su cuenta' do
    expect(steps(turn('hola')).tools).to be_empty
  end

  it 'varias carreras con el mismo precio: solo cuenta la que se nombró', :aggregate_failures do
    runner = turn('precio de Derecho')
    %w[Derecho Psicología].each { |name| seen(runner, "Licenciatura en #{name}") }
    steps(runner).polish('Cuesta $3,221 por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 1)
  end

  it 'una palabra que comparten varias carreras no cuenta para todas', :aggregate_failures do
    runner = turn('informes de Administración')
    ['Licenciatura en Administración', 'Maestría en Administración de Negocios'].each { |title| seen(runner, title) }
    steps(runner).polish('La Licenciatura en Administración cuesta $3,221 por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Administración' => 1)
  end

  it 'con la segunda no repasa la primera, y no se le pide buscar otra vez', :aggregate_failures do
    state['offer_steps'] = { 'Licenciatura en Derecho' => 2 }
    state['offer_now'] = 'Licenciatura en Derecho'
    runner = turn('Está caro', '$1,990', '¿No hay otra beca?')
    both = "Hay dos:\n• Primera beca: 38%, $1,990.\n• Segunda beca: 52%, $1,540."
    expect(steps(runner).problem(both)).to include('una sola oferta')
    expect(steps(runner).corrected(both)).to eq("Hay dos:\n\n• Segunda beca: 52%, $1,540.")
    expect(steps(runner).problem('Segunda beca: 52%, $1,540 y después $1,990.')).to be_nil
    expect(runner.send(:unsearched_question?)).to be(false)
  end

  it 'el precio cuenta aunque lo escriba «3,221 pesos»' do
    steps(turn('¿Cuánto cuesta Derecho?')).polish('Cuesta 3,221 pesos por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 1)
  end

  it 'si pide inscribirse y el mensaje quedó sin liga, va la de su carrera', :aggregate_failures do
    url = 'https://escuela.mx/de/'
    skill = steps(turn('Derecho', 'Cuesta $3,221', 'Ya me quiero inscribir a Derecho'))
    expect(skill.polish("Puede hacerlo en esta liga:\n\n¿Le ayudo en algo más?"))
      .to eq("Puede hacerlo en esta liga:\n#{url}\n\n¿Le ayudo en algo más?")
    expect(skill.polish('Con gusto. ¿Le ayudo en algo más?')).to eq("Con gusto.\n\nLiga para inscribirse: #{url}\n\n¿Le ayudo en algo más?")
    expect(skill.polish("Aquí: #{url}")).to eq("Aquí: #{url}")
    expect(steps(turn('¿Cuánto dura Derecho?')).polish('Dura 3 años.')).to eq('Dura 3 años.')
  end

  it 'dos fichas de la misma carrera llevan una sola cuenta', :aggregate_failures do
    split = 'Licenciatura en Derecho — Datos generales, costos y becas'
    sheet(split, 'viejo')
    runner = turn('¿Cuánto cuesta Derecho?')
    [split, 'Licenciatura en Derecho'].each { |title| expect(seen(runner, title)).to include('$3,221.00') }
    expect(seen(runner, split)).not_to include('1,990')
    steps(runner).polish('Cuesta $3,221 por materia.')
    expect(state['offer_steps']).to eq('Licenciatura en Derecho' => 1)
    runner = turn('¿Cuánto cuesta Derecho?', 'Cuesta $3,221', 'Está caro')
    expect(steps(runner).turn_note).to include('Primera beca')
    expect(seen(runner, split)).not_to include('1,540')
  end

  it 'reconoce de qué carrera se habla y no adivina con empates', :aggregate_failures do
    skill = steps(turn('hola'))
    { 'derecho' => ['Licenciatura en Derecho'], 'la maestria en educacion' => ['Maestría en Educación'],
      'licenciatura en administración' => ['Licenciatura en Administración'], 'psicologia' => ['Licenciatura en Psicología'],
      'gracias' => [] }.each { |said, titles| expect(skill.send(:named_in, said)).to eq(titles) }
    expect(skill.send(:named_in, 'educación').size).to eq(2)
  end

  it 'objetar o pedir menos sí; preguntar por la beca que ya tiene, no', :aggregate_failures do
    ['Está caro', 'no me alcanza', '¿Hay algún descuento?', '¿No hay otra beca más?', '¿Y las becas?', 'algo más barato', '¿qué becas tienen?',
     'becas?', '¿no manejan alguna promoción?', 'Sigue caro'].each { |t| expect(Motor2::Skills::OfferReading.asks_less?(t)).to be(true), t }
    ['¿Cuánto cuesta?', '¿La beca es para toda la carrera?', '¿Qué incluye la beca?', '¿Cómo aplico el descuento?', 'Me quiero inscribir',
     '¿Cuánto dura?', 'gracias'].each { |t| expect(Motor2::Skills::OfferReading.asks_less?(t)).to be(false), t }
  end

  describe 'con la revisión que entiende el mensaje' do
    let(:law) { 'Licenciatura en Derecho' }
    let(:psy) { 'Licenciatura en Psicología' }
    let(:adm) { 'Licenciatura en Administración' }

    def understood(option, wants, words: nil)
      reader = instance_double(Motor2::OfferReader, call: { option: option, words: words, wants: wants })
      allow(Motor2::OfferReader).to receive(:new).and_return(reader)
    end

    it 'la plática de la prueba: vuelve a Administración, le da SU beca y no suelta la segunda', :aggregate_failures do
      state['offer_steps'] = { adm => 1, psy => 2 }
      state['offer_now'] = psy
      understood(adm, :offer)
      skill = steps(turn('x', 'Primera beca de Psicología: $1,990', 'Orale gracias y es la misma beca para administracion?'))
      expect(skill.turn_note).to include(adm, 'Primera beca: 38%', 'https://escuela.mx/ad/')
      skill.polish('Sí, paga $1,990.00 por materia.')
      expect(state['offer_steps']).to eq(adm => 2, psy => 2)

      understood(adm, nil)
      expect(steps(turn('x', '$1,990', 'Ah entonces si hay')).turn_note).to eq('')
      understood(adm, :less)
      expect(steps(turn('x', '$1,990', 'ahí también se me hace caro')).turn_note).to include(adm, 'Segunda beca')
    end

    it 'pregunta por becas sin saber el precio: van el precio y la primera', :aggregate_failures do
      understood(law, :offer)
      skill = steps(turn('¿Qué becas tienen para Derecho?'))
      expect(skill.turn_note).to include('Precio normal', '$3,221', 'Primera beca').and(satisfy { |t| t.exclude?('1,540') })
      expect(skill.problem('Hay una beca: paga $1,990.')).to include('No diste lo que toca')
      expect(skill.problem('El precio normal es $3,221 y con la primera beca paga $1,990.')).to be_nil
      skill.polish('El precio normal es $3,221 y con la primera beca paga $1,990.')
      expect(state['offer_steps']).to eq(law => 2)
    end

    it 'si solo dice que es caro y no sabe el precio, primero el precio' do
      understood(law, :less)
      expect(steps(turn('Derecho ha de ser carísimo')).turn_note).to eq('')
    end

    it 'despedirse o preguntar otro costo no es pedir una beca, aunque la revisión diga que sí', :aggregate_failures do
      state['offer_steps'] = { law => 1 }
      state['offer_now'] = law
      understood(law, :less)
      ['Ah ok gracias', '¿y el título cuánto cuesta?'].each { |said| expect(steps(turn('x', 'y', said)).turn_note).to eq('') }
      expect(steps(turn('x', 'y', '¿y cuánto es lo menos?')).turn_note).to include('Primera beca')
    end

    it 'un nombre de varias: pregunta cuál, y entiende la respuesta', :aggregate_failures do
      understood(adm, nil)
      skill = steps(turn('cuánto cuesta administracion'))
      expect(skill.turn_note).to include('NO HA DICHO CUÁL', adm, 'Maestría en Administración de Negocios')
      expect(state['offer_now']).to be_nil
      expect(steps(turn('administracion', '¿Cuál le interesa?', 'la licenciatura')).turn_note).to eq('')
      expect(state['offer_now']).to eq(adm)
    end

    it 'si la escribió como venía en la lista que se le dio, no se le pregunta otra vez' do
      understood(adm, nil)
      steps(turn('¿qué carreras tienen?', "Licenciaturas:\n• Administración\n• Derecho", 'administracion'))
      expect(state['offer_now']).to eq(adm)
    end

    it 'entiende otro nombre, y con dos nombradas la que pide', :aggregate_failures do
      understood(law, nil, words: 'leyes')
      steps(turn('info de leyes'))
      expect(state['offer_now']).to eq(law)
      understood(law, :offer)
      expect(steps(turn('¿la beca de psicología aplica en derecho?')).turn_note).to include(law)
    end

    it 'preguntó por becas sin decir de cuál: se le pregunta, y su respuesta es para esa beca', :aggregate_failures do
      understood(adm, :offer, words: 'becas') # la revisión adivinó una que nadie nombró
      skill = steps(turn('¿tienen becas?'))
      expect(skill.turn_note).to include('sin decir de cuál')
      expect(skill.problem('Sí, las becas dependen de la carrera. ¿Cuál le interesa?')).to be_nil
      expect(state['offer_now']).to be_nil
      understood(psy, nil, words: 'psicologia')
      expect(steps(turn('¿tienen becas?', '¿De cuál carrera?', 'psicologia')).turn_note).to include(psy, '$3,221', 'Primera beca')
      expect(state['offer_asked']).to be_nil
    end

    it 'ya se sabe la carrera: no se le enseña lo de otra, y se busca la suya', :aggregate_failures do
      state['offer_now'] = adm
      understood(adm, nil)
      rows = ->(*titles) { [{ fuente: 'x', tipo: 'canned', resultados: titles.map { |t| { codigo: t, informacion: 'x' } } }] }
      titles = ->(found) { found.first[:resultados].pluck(:codigo) }
      skill = steps(turn('x', 'y', '¿cuánto cuesta titularse?'))
      searched = []
      got = skill.own_results('costo de titulación', rows.call('Maestría en Educación', 'Horario')) do |q|
        (searched << q) && rows.call(adm, law, 'Horario')
      end
      expect(searched).to eq(["costo de titulación #{adm}"])
      expect(titles.call(got)).to eq([adm, 'Horario'])
      expect(titles.call(skill.own_results('horario', rows.call('Horario')) { raise 'no busca otra vez' })).to eq(['Horario'])
      expect(titles.call(skill.own_results('precio de Derecho', rows.call(law)) { raise 'pidió otra' })).to eq([law])
    end

    it 'no puede negar una beca que sí hay', :aggregate_failures do
      state['offer_steps'] = { adm => 1 }
      state['offer_now'] = adm
      understood(adm, nil)
      denial = 'Cuesta $3,221. No contamos con una beca específica para esta carrera.'
      expect(steps(turn('x', 'y', '¿la beca de allá?')).problem(denial)).to include('sí hay', 'Primera beca')
      skill = steps(turn('x', 'y', '¿cuánto dura?'))
      expect(skill.problem(denial)).to include('No digas que no hay')
      expect(skill.corrected(denial)).to eq('Cuesta $3,221.')
      state['offer_steps'] = { adm => 3 }
      expect(steps(turn('x', 'y', '¿cuánto dura?')).problem('No hay más becas.')).to be_nil
    end

    it 'la liga de otra carrera no se agrega', :aggregate_failures do
      state['offer_now'] = adm
      understood(adm, nil)
      skill = steps(turn('x', 'y', '¿cuánto cuesta titularse?'))
      expect(skill.other_option?('Licenciatura en Ciencias de la Educación — Plan de estudios')).to be(true)
      [adm, "#{adm} — Plan de estudios", 'Horario'].each { |title| expect(skill.other_option?(title)).to be(false) }
    end

    it 'si la revisión falla, siguen las palabras' do
      allow(Motor2::OfferReader).to receive(:new).and_return(instance_double(Motor2::OfferReader, call: nil))
      state['offer_steps'] = { law => 1 }
      expect(steps(turn('x', 'y', 'Derecho está caro')).turn_note).to include('Primera beca')
    end
  end

  it 'en un recordatorio no avanza', :aggregate_failures do
    state['offer_steps'] = { 'Licenciatura en Derecho' => 1 }
    state['offer_now'] = 'Licenciatura en Derecho'
    expect(steps(turn('Está caro', mode: :attempt)).turn_note).to eq('')
  end

  it 'la liga de la ficha no se agrega sola al precio; si la pide, sí', :aggregate_failures do
    runner = turn('¿Cuánto cuesta Derecho?')
    row = [{ codigo: 'Licenciatura en Derecho', informacion: 'x' }].first.stringify_keys
    runner.instance_variable_set(:@last_customer, '¿Cuánto cuesta Derecho?')
    expect(runner.send(:price_only?, row)).to be(true)
    runner.instance_variable_set(:@last_customer, '¿Dónde me inscribo?')
    expect(runner.send(:price_only?, row)).to be(false)
  end
end
