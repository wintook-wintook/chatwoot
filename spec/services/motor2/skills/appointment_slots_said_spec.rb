# frozen_string_literal: true

require 'rails_helper'

# 2026-12-15: «¿Con cuál horario te quedas?» sin decir cuáles (corrección, para todos) y
# «¿Qué día te gustaría?» en vez de ofrecer horarios (comportamiento, solo campañas, prospectos y clientes).
RSpec.describe Motor2::Skills::AppointmentSlotsSaid do
  let(:base) do
    Class.new do
      attr_accessor :config, :tools

      def polish(reply) = reply

      def instructions = '- CITAS: ofrécela.'

      private

      def offered!(rows) = rows
    end
  end
  let(:function) { Motor2::Functions::Prospects.allocate }
  let(:skill) do
    base.prepend(described_class).new.tap do |s|
      s.config = instance_double(Motor2::Config, function: function)
      s.tools = [{ type: 'function', function: { name: 'ver_horarios' } }]
      s.send(:offered!, [{ inicio: '2026-12-15T09:00', texto: 'martes 15 de diciembre, 09:00', con: 'Mariana' },
                         { inicio: '2026-12-15T11:00', texto: 'martes 15 de diciembre, 11:00', con: 'Mariana' }])
    end
  end

  it 'los pone antes de la pregunta si no los dijo' do
    expect(skill.polish('¿Con cuál horario te quedas?'))
      .to eq("• martes 15 de diciembre, 09:00 con Mariana\n• martes 15 de diciembre, 11:00 con Mariana\n\n¿Con cuál horario te quedas?")
  end

  it 'si ya los dijo, no cambia nada' do
    expect(skill.polish('Tengo el martes a las 09:00. ¿Te lo agendo?')).to eq('Tengo el martes a las 09:00. ¿Te lo agendo?')
  end

  it 'le pide ofrecer los horarios más próximos en vez de preguntar el día (con ver_horarios)' do
    expect(skill.instructions).to include('NO le preguntes qué día')
    skill.tools = []
    expect(skill.instructions).to eq('- CITAS: ofrécela.')
  end

  it 'escribir los horarios es corrección: aplica a todos; no preguntar el día, solo donde se probó' do
    [Motor2::Functions::CampaignSeller, Motor2::Functions::Customers, Motor2::Functions::Collections].each do |klass|
      skill.config = instance_double(Motor2::Config, function: klass.allocate)
      expect(skill.polish('¿Alguno de esos?')).to include('• martes 15')
    end
    expect(skill.instructions).to eq('- CITAS: ofrécela.') # Cobranza: sin el cambio de comportamiento
  end
end
