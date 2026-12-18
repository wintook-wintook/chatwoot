# frozen_string_literal: true

require 'rails_helper'

# Comunicar — lo que el código cuida de la respuesta: si no sabe, se pasa (aunque el modelo solo pregunte si lo pasa), y
# no cierra ofreciendo más. Las frases son de pruebas con IA real (2026-12-12).
RSpec.describe Motor2::CommunicateChecks do
  let(:function) { instance_double(Motor2::Functions::CampaignSeller, communicate?: true, not_found: rule) }
  let(:rule) { 'handoff' }
  let(:host) do
    Class.new do
      include Motor2::CommunicateChecks
      attr_reader :decision

      def initialize(function)
        @mode = :reply
        @config = Struct.new(:function, :voice).new(function, { 'signature' => 'Equipo Norte' })
        @trace = Motor2::Trace.new
        @last_customer = '¿Tienen estacionamiento?'
      end

      def run(_messages) = 'Con gusto te paso.'
      def clean(text) = text
      # lo que sí sabe: campaign_checks_spec
      def knows_answer? = false
      def campaign_question? = true
    end.new(function)
  end

  def check(text) = host.send(:ensure_communicate, [], text)

  ['No tengo el dato exacto de cuántos cajones hay. ¿Quieres que te pase con una persona del equipo para que te lo confirme?',
   'No encontré esa información.', '¿Te paso con alguien del equipo?'].each do |text|
    it "si no sabe, lo pasa: «#{text.first(40)}…»" do
      expect(check(text)).to eq(described_class::PASS_TEXT)
      expect(host.decision).to eq(['handoff', 'Preguntó algo que no está en la información: «¿Tienen estacionamiento?»'])
    end
  end

  it 'contestar que algo no hay no es «no sé»' do
    expect(check('No tenemos servicio los domingos; abrimos de lunes a viernes.')).to include('No tenemos servicio')
    expect(host.decision).to be_nil
  end

  it 'quita el ofrecimiento del final; una pregunta que aclara se queda' do
    expect(check('¡Con gusto! 😊 ¿Quieres que te mande la información completa del cambio?')).to eq('¡Con gusto! 😊')
    expect(check("Abrimos de 9 a 18 h.\n\n¿Te gustaría que te pase el mapa? 📍")).to eq('Abrimos de 9 a 18 h.')
    expect(check("Regresamos el 7. ¿Quieres que te pase el teléfono? \n\nequipo norte")).to eq("Regresamos el 7. \n\nequipo norte")
    expect(check('Claro. ¿De qué sucursal me hablas?')).to eq('Claro. ¿De qué sucursal me hablas?')
  end

  context 'when eligieron solo decirlo' do
    let(:rule) { 'silent' }

    it 'no lo pasa' do
      expect(check('No tengo ese dato. ¿Quieres que te mande el horario?')).to eq('No tengo ese dato.')
      expect(host.decision).to be_nil
    end
  end

  it 'en los demás agentes no toca nada' do
    other = instance_double(Motor2::Functions::Prospects)
    runner = host
    runner.instance_variable_set(:@config, Struct.new(:function).new(other))
    expect(runner.send(:ensure_communicate, [], 'No tengo ese dato. ¿Quieres que te llame?')).to eq('No tengo ese dato. ¿Quieres que te llame?')
  end

  it 'antes de pasarlo revisa, una vez, si la empresa dijo qué hacer en ese caso' do
    function = instance_double(Motor2::Functions::CampaignSeller, before_handoff: 'Antes de pasarlo, lee otra vez LA FICHA')
    turn = instance_double(Motor2::Runner, config: instance_double(Motor2::Config, function: function), flow_skill: nil, asked_person?: false,
                                           other_topic?: false, handoff_hint: 'Antes de pasarlo, lee otra vez LA FICHA')
    skill = Motor2::Skills::Handoff.new(turn)
    expect(skill.send(:read_again)).to include('lee otra vez')
    expect(skill.send(:read_again)).to be_nil
  end
end
