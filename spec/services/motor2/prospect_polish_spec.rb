# frozen_string_literal: true

require 'rails_helper'

# «Atención a prospectos» — cómo escribe (2026-12-24): lo que asegura el código, con ejemplos de varios giros.
RSpec.describe Motor2::ProspectPolish do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:template) { agent('prospects') }

  def agent(kind, settings = {})
    Motor2::Functions::Form.new(account, { kind: kind, name: "Agente #{SecureRandom.hex(3)}", enabled: false, inbox_ids: [],
                                           settings: { 'question_list' => ['¿Qué buscas?'] }.merge(settings) }, user: admin).save
  end

  def runner(said, from: template, state: { 'answers' => { '¿Qué buscas?' => 'algo' } }, evidence: [])
    Motor2::Runner.new(Motor2::Config.new(from), state: Motor2::State.new(state), history: []).tap do |turn|
      turn.instance_variable_set(:@skills, [])
      turn.instance_variable_set(:@last_customer, said)
      turn.evidence.concat(evidence)
    end
  end

  def polish(said, text, **) = runner(said, **).send(:prospect_wording, text)

  it 'a una pregunta de datos no contesta «¡Claro que sí!»; a una petición, sí', :aggregate_failures do
    expect(polish('¿dónde están?', '¡Claro que sí! Estamos en Tepic.')).to eq('Estamos en Tepic.')
    expect(polish('¿qué incluye el facial?', 'Claro, incluye limpieza.')).to eq('Incluye limpieza.')
    expect(polish('¿me pasas la lista?', '¡Claro que sí! Aquí va.')).to eq('¡Claro que sí! Aquí va.')
    expect(polish('¿dónde están?', 'Claro que sí.')).to eq('Claro que sí.')
  end

  it 'quita la pregunta que no se entiende sola y deja la concreta', :aggregate_failures do
    expect(polish('hola', 'Hay dos lotes. ¿Quieres?')).to eq('Hay dos lotes.')
    expect(polish('hola', 'Hay dos lotes. ¿Quieres ver el plano?')).to eq('Hay dos lotes. ¿Quieres ver el plano?')
  end

  it 'a un «gracias» no le insiste con otra pregunta' do
    expect(polish('gracias', '¡De nada, Laura! ¿Quieres ver más casas?')).to eq('¡De nada, Laura!')
  end

  it 'no ofrece fotos de unidades que no tienen' do
    type = UnitType.new(account: account, name: 'Casa', fields: [])
    type.save!(validate: false)
    unit = InventoryUnit.new(account: account, unit_type: type, code: 'C1', values: {}, listed_on: Time.zone.today)
    unit.save!(validate: false)
    offered = { 'unidades' => [{ 'id' => unit.id, 'titulo' => 'Casa Roma' }] }
    expect(polish('ok', 'Hay una. ¿Te paso más detalles o fotos de la casa?', state: offered)).to eq('Hay una. ¿Te paso más detalles de la casa?')
    expect(polish('ok', 'Hay una. ¿Quieres fotos?', state: offered)).to eq('Hay una.')
  end

  describe 'la liga de la respuesta de la empresa' do
    let(:address) { 'Calle Roble No. 30, Jardines del Valle, Zapopan' }
    let(:evidence) do
      ["Respuestas predefinidas: #{[{ codigo: 'visita', informacion: "¡Ven!\n📍 #{address}\nhttps://maps.app.goo.gl/abc\nAbrimos diario" }].to_json}"]
    end

    it 'si dio la dirección sin el mapa, lo pone junto; si habló de otra cosa, no', :aggregate_failures do
      reply = polish('¿dónde están?', "Estamos en #{address}.\n\n¿Qué día vienes?", evidence: evidence)
      expect(reply).to eq("Estamos en #{address}.\nhttps://maps.app.goo.gl/abc\n\n¿Qué día vienes?")
      expect(polish('¿abren diario?', 'Sí, abrimos diario.', evidence: evidence)).to eq('Sí, abrimos diario.')
      with_link = "#{address}: https://maps.app.goo.gl/abc"
      expect(polish('¿dónde están?', with_link, evidence: evidence)).to eq(with_link)
    end
  end

  it 'los demás agentes no pasan por aquí' do
    text = '¡Claro que sí! Estamos en Tepic. ¿Quieres?'
    expect(polish('¿dónde están?', text, from: agent('customers'))).to eq(text)
    expect(Motor2::Config.new(agent('customers')).function.prompt).not_to include('CÓMO ESCRIBES')
  end

  it 'las predefinidas: con sus palabras o, si lo eligió, tal cual', :aggregate_failures do
    expect(Motor2::Config.new(template).function.prompt).to include('son información, no un guion')
    exact = agent('prospects', 'canned_mode' => 'exact')
    expect(Motor2::Config.new(exact).function.prompt).to include('completa y tal cual')
    own = '¡Claro que sí! Todos los cortes incluyen lavado y secado. ¿Agendamos?'
    found = ["Respuestas predefinidas: #{[{ codigo: 'cortes', informacion: own }].to_json}"]
    reply = 'Los cortes incluyen lavado y también secado.'
    expect(polish('¿qué incluye?', reply, from: exact, evidence: found)).to eq(own)
    expect(polish('¿qué incluye?', reply, evidence: found)).to eq(reply)
  end

  it '«¿me pasas fotos?» después de una lista no es de la última que se le mostró', :aggregate_failures do
    skill = Motor2::Skills::Conversation.new(runner(''))
    offered = [{ 'id' => 1, 'titulo' => 'LOTE 3 MZ 1' }, { 'id' => 2, 'titulo' => 'CASA ROMA 2020' }]
    points = lambda do |said|
      skill.instance_variable_set(:@customer, said)
      skill.send(:points_to_one?, offered)
    end
    expect(points.call('¿me puedes pasar fotos?')).to be(false)
    expect(points.call('fotos de la casa')).to be(true)
    expect(points.call('fotos de esa')).to be(true)
  end
end
