# frozen_string_literal: true

require 'rails_helper'

# 2026-12-09: el formato de los mensajes de los agentes (por omisión o el de «Cómo habla tu empresa»).
RSpec.describe AgentBase::MessageFormat do
  let(:format) { described_class::DEFAULTS }
  let(:second) { { first: false, closing: false } }

  def apply(text, **opts) = described_class.apply(text, format: opts.delete(:format) || format, **opts)

  it 'sin nada guardado: los de omisión; guarda solo opciones válidas' do
    account = create(:account)
    expect(described_class.get(account)).to eq(described_class::DEFAULTS)
    described_class.update!(account, { 'emojis' => 'none', 'bold' => 'otro', 'notes' => ' siempre con su nombre ' })
    expect(described_class.get(account)).to include('emojis' => 'none', 'bold' => 'key', 'notes' => 'siempre con su nombre')
  end

  it 'espacios: sin dobles, sin espacio antes del signo y a lo más un renglón vacío' do
    expect(apply("Hola  Mario ,  ¿ qué buscas ?\n\n\n\nSaludos")).to eq("Hola Mario, ¿qué buscas?\n\nSaludos")
  end

  it 'un mensaje largo: párrafos cortos y la pregunta aparte (aunque vaya pegada a una liga); los cortos juntos' do
    long = 'Hola, te puedo ofrecer estos horarios para que vengas a ver el sedán: miércoles 9 de diciembre a las 14:00 o a ' \
           'las 16:00, o jueves 10 a las 09:00, todos con Mariana. También puedes elegir aquí: https://x.com/reservar/abc ' \
           '¿Cuál prefieres?'
    expect(apply(long).split("\n\n")).to eq(['Hola, te puedo ofrecer estos horarios para que vengas a ver el sedán: miércoles 9 de ' \
                                             'diciembre a las 14:00 o a las 16:00, o jueves 10 a las 09:00, todos con Mariana.',
                                             'También puedes elegir aquí: https://x.com/reservar/abc', '¿Cuál prefieres?'])
    expect(apply('Gracias, Mario. ¿Qué buscas?')).to eq('Gracias, Mario. ¿Qué buscas?')
    expect(apply(long, format: format.merge('spacing' => 'compact'))).not_to include("\n")
  end

  it 'por canal: WhatsApp con *un asterisco* y sin markdown; Facebook sin marcas' do
    text = "## Precios\n**Plan básico**: $500\n- Soporte\nMás info [aquí](https://k.com/p)"
    expect(apply(text, channel: 'Channel::Whatsapp')).to eq("Precios\n*Plan básico*: $500\n• Soporte\nMás info aquí: https://k.com/p")
    expect(apply(text, channel: 'Channel::FacebookPage')).to start_with("Precios\nPlan básico: $500")
  end

  it 'emojis: uno como máximo por omisión; ninguno si así lo pide' do
    expect(apply('Hola 😊 bienvenido 🎉')).to eq('Hola 😊 bienvenido')
    expect(apply('Hola 😊 bienvenido 🎉', format: format.merge('emojis' => 'none'))).to eq('Hola bienvenido')
  end

  it 'firma: en el primer mensaje y al despedirse sí; a media plática no' do
    text = "¿Qué buscas?\n\n— Equipo ACME"
    expect(apply(text, signature: '— Equipo ACME', turn: { first: true, closing: false })).to end_with('Equipo ACME')
    expect(apply(text, signature: '— Equipo ACME', turn: second)).to eq('¿Qué buscas?')
    expect(apply(text, signature: '— Equipo ACME', turn: { first: false, closing: true })).to end_with('Equipo ACME')
  end

  it 'las reglas para la IA llevan lo que pidió la empresa' do
    block = described_class.prompt_block(format.merge('notes' => 'Siempre con el nombre del cliente'))
    expect(block).to include('FORMATO DE TUS MENSAJES', 'Un emoji como máximo', 'una por renglón', 'Siempre con el nombre del cliente')
  end
end
