# frozen_string_literal: true

require 'rails_helper'

# «Cobranza» (2026-12-08, al aplicarle lo de Atención a prospectos): lo que el código hace cumplir aunque el modelo no.
RSpec.describe Motor2::Skills::Collections do
  let(:summary_text) { "Resumen de saldo pendiente — Grúas\n• Factura A-1 · $15,000.00 MXN\nTotal: $15,000.00 MXN" }
  let(:trace) { Motor2::Trace.new }
  let(:turn) { instance_double(Motor2::Runner, mode: :reply, trace: trace, last_customer: said) }
  let(:skill) do
    described_class.allocate.tap do |s|
      s.instance_variable_set(:@turn, turn)
      allow(s).to receive_messages(customer: instance_double(ReceivableCustomer), trace: trace)
    end
  end
  let(:said) { 'Hola, ¿cuánto debo?' }

  before { allow(Receivables::Summary).to receive(:new).and_return(instance_double(Receivables::Summary, text: summary_text)) }

  it 'si pregunta cuánto debe y no se lo dio, se le pone el resumen tal cual' do
    expect(skill.polish('¿Quieres los datos para pagar?')).to eq("#{summary_text}\n\n¿Quieres los datos para pagar?")
    expect(skill.polish("Aquí está: #{summary_text}")).to eq("Aquí está: #{summary_text}")
  end

  context 'when dice que ya pagó' do
    let(:said) { 'ya pagué' }

    it 'no le promete «no te volveremos a cobrar» si no se registró con ya_pague' do
      reply = 'Gracias, Laura. Mientras tanto no te volveremos a cobrar esa factura. ¿Algo más?'
      expect(skill.polish(reply)).to eq('Gracias, Laura. ¿Algo más?')
    end

    it 'si lo repite, se le pide registrarlo en ese turno' do
      skill.prepare([{ role: 'user', content: 'ya pagué ayer' }, { role: 'assistant', content: '¿Me mandas el comprobante?' },
                     { role: 'user', content: 'no lo tengo, pero ya pagué' }])
      expect(skill.turn_note).to include('llama ya_pague AHORA')
    end
  end

  context 'when pide un descuento o convenio' do
    let(:said) { '¿me hacen un descuento si pago hoy?' }

    it 'se pasa al cobrador sin decirle si hay o no' do
      skill.prepare([{ role: 'user', content: said }])
      expect(skill.turn_note).to include('pasar_a_humano')
    end
  end
end
