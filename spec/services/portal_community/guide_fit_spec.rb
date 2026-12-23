require 'rails_helper'

# 23/12/2026: el chat de Dali solo leía los primeros 3,000 caracteres de cada guía.
RSpec.describe PortalCommunity::GuideFit do
  let(:filler) { Array.new(12) { |i| "- Relleno #{i}: #{'texto de otra cosa ' * 12}" }.join("\n") }
  let(:guide) do
    "## Para qué sirve\nConectar tus bandejas.\n\n## Generalidades\n#{filler}\n\n" \
      "### Conectar un Gmail\n1. Usa el servidor imap.gmail.com.\n   - Puerto 993.\n\n## Final\n#{filler}"
  end

  it 'una guía que cabe va completa' do
    expect(described_class.call("## A\n\nHola", 'hola', 100)).to eq("## A\n\nHola")
  end

  it 'de una larga trae la sección de lo que se pregunta, con su encabezado, y el inicio' do
    text = described_class.call(guide, 'conectar mi gmail', 1500)
    expect(text).to start_with("## Para qué sirve\nConectar tus bandejas.")
    expect(text).to include("### Conectar un Gmail\n1. Usa el servidor imap.gmail.com.\n   - Puerto 993.")
    expect(text).to include(described_class::GAP)
    expect(text.size).to be <= 1500
  end

  it 'si nada coincide, se corta al final como antes' do
    expect(described_class.call(guide, 'zzzzz', 500)).to eq(guide.truncate(500))
  end

  it 'todas las guías reales quedan dentro del tope' do
    max = PortalCommunity::DaliGuides::CHARS
    sizes = Assistant::Guides.load_files.map { |g| described_class.call(g.body, 'conectar cuenta de correo whatsapp', max).size }
    expect(sizes.max).to be <= max
  end

  it 'lo que se perdía en guías reales ahora llega' do
    guides = Assistant::Guides.load_files.index_by(&:key)
    fit = ->(key, query) { described_class.call(guides[key].body, query, PortalCommunity::DaliGuides::CHARS) }
    expect(fit.call('bandejas_integraciones', 'conectar cuenta de correo gmail')).to include('imap.gmail.com')
    expect(fit.call('bandejas_integraciones', 'error mensajes de whatsapp no se envían')).to include('Revisar por qué WhatsApp')
    expect(fit.call('agentes_atencion_prospectos', 'agente ofrecer citas solo en horario de atención'))
      .to include('dentro del horario de atención de la bandeja')
  end
end
