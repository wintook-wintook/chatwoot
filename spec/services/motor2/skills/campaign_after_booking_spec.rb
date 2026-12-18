# frozen_string_literal: true

require 'rails_helper'

# Campañas con cita (2026-12-15): al agendar, la respuesta dice quién lo atiende después, antes de la pregunta final.
RSpec.describe Motor2::Skills::CampaignAfterBooking do
  let(:base) do
    Class.new do
      attr_accessor :trace, :state, :function, :config

      def polish(reply) = reply
    end
  end
  let(:skill) do
    base.prepend(described_class).new.tap do |s|
      s.trace = Motor2::Trace.new.tap { |t| t.tool('agendar_cita', {}, { ok: true }) }
      s.state = { 'appointments' => [{ 'with' => 'Mariana' }] }
      s.function = instance_double(Motor2::Functions::CampaignSeller, answer: nil)
      s.config = instance_double(Motor2::Config, account: nil)
    end
  end

  it 'al agendar agrega quién lo atiende, antes de la pregunta' do
    expect(skill.polish('Quedó agendada tu cita con Mariana. ¿Algo más?'))
      .to eq("Quedó agendada tu cita con Mariana.\n\nCualquier cambio o duda, te atiende Mariana por aquí.\n\n¿Algo más?")
  end

  it 'si ya lo dijo, o no agendó en este turno, no cambia nada' do
    expect(skill.polish('Listo. Cualquier cambio, aquí estoy.')).to eq('Listo. Cualquier cambio, aquí estoy.')
    skill.trace = Motor2::Trace.new
    expect(skill.polish('¿Qué horario prefieres?')).to eq('¿Qué horario prefieres?')
  end
end
