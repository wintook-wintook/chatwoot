# frozen_string_literal: true

require 'rails_helper'

# Plática guiada (2026-12-09) — Motor2::Skills::Conversation: memoria de la plática, etapas, intentos (no muros),
# entender el mensaje y datos tal cual de sus fuentes. OpenAI no se llama: las herramientas y el acabado se llaman directo.
RSpec.describe Motor2::Skills::Conversation do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte', email: nil) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:settings) { { 'price_source' => 'units', 'required_contact' => %w[email company] } }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id], settings: settings },
                                user: admin).save
  end
  let(:state) { Motor2::State.new }
  let(:history) { [] }
  let(:runner) { Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, history: history) }
  let(:cars) { UnitType.create!(UnitSales::Presets.find('car').merge('account_id' => account.id)) }
  let(:slots) do
    [{ 'inicio' => '2026-12-10T10:00', 'texto' => 'jueves 10 de diciembre, 10:00' },
     { 'inicio' => '2026-12-10T12:00', 'texto' => 'jueves 10 de diciembre, 12:00' }]
  end

  def skill = runner.send(:find_skill, 'conversation')

  def say(*turns)
    history.replace(turns.each_with_index.map { |text, i| { role: i.even? ? 'user' : 'assistant', content: text } })
    runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
    runner.send(:turn_history)
    skill
  end

  def unit(code, values) = InventoryUnit.create!(account: account, unit_type: cars, code: code, price: 200_000, status: :available, values: values)

  it 'prendida para los agentes listos; la cuenta la puede apagar' do
    expect(say('hola')).to be_present
    Motor2::Guided.set!(account, false)
    off = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: state, history: [])
    expect(Motor2::Skills.for(off).map(&:key)).not_to include('conversation')
  end

  describe 'memoria de la plática' do
    before { state['offered_slots'] = slots }

    it 'no vuelve a saludar ni repite la lista de horarios que ya dio; si la pide, sí' do
      said = "Te ofrezco:\n• jueves 10 de diciembre, 10:00\n• jueves 10 de diciembre, 12:00\n¿Cuál prefieres?"
      conv = say('hola', said, '¿cuántos kilómetros tiene?')
      expect(conv.memory).to include('Ya saludaste', 'Ya le diste estos horarios')

      reply = "Hola, tiene 45,000 km.\n\nPara verlo:\n• jueves 10 de diciembre, 10:00\n• jueves 10 de diciembre, 12:00"
      expect(conv.polish(reply)).to eq("Tiene 45,000 km.\n\n¿Te aparto alguno de los horarios que te pasé?")

      prose = 'Sí, tenemos un Honda Civic 2016. Puedes verlo el jueves 10 de diciembre, 10:00 o a las 12:00.'
      expect(conv.polish(prose)).to eq("Sí, tenemos un Honda Civic 2016.\n\n¿Te aparto alguno de los horarios que te pasé?")

      again = say('hola', said, 'sí, ¿qué horarios tienes?')
      expect(again.polish(reply)).to include('• jueves 10 de diciembre, 10:00')
    end
  end

  describe 'etapas' do
    it 'antes de entender qué busca no da horarios; con lo que busca, primero opciones; si pide la cita, sí' do
      expect(say('hola').slots_gate[:error]).to include('Todavía no sabes qué busca')

      understood(quiere: 'busca_algo', busca: 'sedán familiar')
      conv = say('busco un sedán familiar')
      expect(conv.slots_gate[:error]).to include('Primero muéstrale opciones')
      expect(conv.turn_note).to include('LO QUE TOCA AHORA (etapa: opciones)')

      state['unidades'] = [{ 'id' => 1, 'titulo' => 'Kia Forte' }]
      expect(say('busco un sedán familiar').slots_gate).to be_nil

      state.values.delete('unidades')
      expect(say('quiero agendar una cita').slots_gate).to be_nil
    end
  end

  describe 'intentos, no muros' do
    it '«no tengo» cuenta como respuesta: ya no se exige, no se le vuelve a pedir y se avisa una vez' do
      conv = say('hola', '¿Me compartes tu correo y el nombre de tu empresa?', 'no tengo')
      expect(runner.noted_contact).to include('correo' => 'NO LO TIENE', 'empresa' => 'NO LO TIENE')
      expect(Motor2::Config.new(agent).function.missing_contact(contact, runner.noted_contact)).to be_empty
      expect(conv.turn_note).to include('No tiene correo ni empresa')
      expect(state['platica']['avisado']).to eq(%w[correo empresa])
    end

    it 'si ya se le pidió 2 veces y no lo dio, se sigue sin él' do
      say('hola', '¿Me das tu correo?', 'para qué', '¿Me compartes tu correo, por favor?', 'busco un auto')
      expect(runner.noted_contact).to include('correo' => 'NO LO TIENE')
      expect(runner.noted_contact).not_to have_key('empresa')
    end
  end

  describe 'intentos en las preguntas para calificar' do
    let(:settings) { { 'price_source' => 'units', 'question_list' => ['¿Cuántos hijos tienes?'] } }

    it 'la que ya hizo 2 veces sin respuesta ya no se exige' do
      say('hola', '¿Cuántos hijos tienes?', '¿qué me ofreces?', 'Tenemos estas. ¿Cuántos hijos tienes?', 'mándame foto')
      expect(state['answers']).to include('¿Cuántos hijos tienes?' => described_class::NO_ANSWER)
      expect(runner.send(:find_skill, 'qualify').required_question).to be_nil
    end
  end

  describe 'entender el mensaje' do
    before do
      unit('A1', { brand: 'Honda', model: 'Civic', year: 2016, body: 'Sedán' })
      state['unidades'] = [{ 'id' => InventoryUnit.last.id, 'titulo' => 'Honda Civic 2016' }]
    end

    it 'pide la foto de una unidad sin fotos: lo dice y un archivo general no va en su lugar' do
      understood(quiere: 'foto', sobre: 1)
      conv = say('mándame una foto')
      expect(conv.turn_note).to include('«Honda Civic 2016 Sedán» no tiene fotos', 'No mandes otro archivo').or include('no tiene fotos')
      expect(conv.photo_request?).to be(true)
    end

    # 2026-12-17 (Seminuevos Valera): sin fotos en el inventario se ofrecía la visita aunque la empresa tenía la liga de
    # su catálogo en una predefinida.
    context 'with respuestas de la empresa para contestar dudas' do
      let(:settings) { { 'price_source' => 'units', 'doubts' => 'answer' } }

      before { allow(runner.config).to receive(:skill_on?).and_call_original }

      it 'sin fotos en el inventario: primero busca el catálogo o la liga de fotos de la empresa' do
        allow(runner.config).to receive(:skill_on?).with(:knowledge).and_return(true)
        understood(quiere: 'foto', sobre: 1)
        expect(say('mándame una foto').turn_note).to include('no tiene fotos en el inventario', 'buscar_en_fuentes con «catálogo fotos»')
      end

      it 'pide fotos sin que se sepa de cuál: también busca primero el catálogo' do
        allow(runner.config).to receive(:skill_on?).with(:knowledge).and_return(true)
        state['unidades'] = []
        understood(quiere: 'foto')
        expect(say('¿tienes fotos?').turn_note).to include('Pide fotos en general', 'buscar_en_fuentes')
      end
    end

    it '«¿qué me ofreces?»: buscar todo lo disponible, no solo un tipo' do
      understood(quiere: 'ver_todo')
      expect(say('¿qué me puedes ofrecer?').turn_note).to include('buscar_unidades sin lo_que_busca')
    end
  end

  describe 'datos tal cual de sus fuentes' do
    it 'quita los juicios que la ficha no dice' do
      conv = say('¿cuántos km tiene?')
      runner.evidence << 'Inventario de unidades: {"titulo":"Nissan Sentra","km":566666}'
      expect(conv.polish('El Nissan Sentra tiene 566,666 km, con buen kilometraje.')).to eq('El Nissan Sentra tiene 566,666 km.')
    end

    it 'un kilometraje que no salió de sus herramientas se revisa' do
      say('¿cuántos km tiene?')
      expect(runner.send(:unsourced?, 'Tiene 45,000 km.')).to be(true)
      runner.seen << '{"km":45000}'
      expect(runner.send(:unsourced?, 'Tiene 45,000 km.')).to be(false)
    end
  end
end
