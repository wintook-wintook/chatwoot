require 'rails_helper'

# docs/dali_soporte_canales_plan.md C3: lo que no cabe en un botón va con número; nunca se corta el nombre de una empresa.
RSpec.describe DaliChannels::Format do
  def format_for(type, provider: 'whatsapp_cloud', medium: 'whatsapp')
    channel = Struct.new(:provider, :medium).new(provider, medium)
    described_class.new(Struct.new(:channel_type, :channel).new(type, channel))
  end

  let(:whatsapp) { format_for('Channel::Whatsapp') }
  let(:telegram) { format_for('Channel::Telegram') }

  it 'negritas y ligas como las pinta cada canal' do
    markdown = "## Pasos\n**Entra** a [Correo](/hc/a/b)"
    base = described_class.base
    expect(whatsapp.text(markdown)).to eq("Pasos\n*Entra* a Correo: #{base}/hc/a/b")
    expect(format_for('Channel::Instagram').text(markdown)).to eq("Pasos\nEntra a Correo: #{base}/hc/a/b")
    expect(telegram.text(markdown)).to include("**Entra** a [Correo](#{base}/hc/a/b)")
  end

  it 'WhatsApp: hasta 3 botones de 20 letras y texto corto' do
    expect(whatsapp.buttons(%w[Acme Beta], 'x').pluck('title')).to eq(%w[Acme Beta])
    expect(whatsapp.buttons(%w[A B C D], 'x')).to be_nil
    expect(whatsapp.buttons(['Comercializadora del Norte'], 'x')).to be_nil
    expect(whatsapp.buttons(%w[Acme], 'x' * 1001)).to be_nil
    expect(whatsapp.buttons([], 'x')).to be_nil
  end

  it 'Telegram regresa hasta 64 bytes, y sin botones en UnoAPI, Twilio, Instagram, TikTok ni LINE' do
    expect(telegram.buttons(['Comercializadora del Norte'], 'x')).to be_present
    expect(telegram.buttons(['ñ' * 33], 'x')).to be_nil
    others = [format_for('Channel::Whatsapp', provider: 'unoapi'), format_for('Channel::TwilioSms'), format_for('Channel::Instagram'),
              format_for('Channel::Tiktok'), format_for('Channel::Line')]
    expect(others.map { |format| format.buttons(%w[Acme], 'x') }).to all(be_nil)
  end

  it 'parte los mensajes largos sin perder nada y dentro del límite' do
    text = Array.new(600) { |n| "palabra#{n}" }.join(' ')
    parts = format_for('Channel::Instagram').split(text)
    expect(parts.map(&:length).max).to be <= 850
    expect(parts.join(' ')).to eq(text)
    expect(whatsapp.split('corto')).to eq(['corto'])
    expect(format_for('Channel::Instagram').split('x' * 2000).sum(&:length)).to eq(2000)
  end

  it 'el número o el botón es la opción; lo demás se queda igual' do
    choices = %w[Acme Beta]
    { '2' => 'Beta', '1)' => 'Acme', 'la 2' => 'Beta', 'acme' => 'Acme', '3' => '3', '#407' => '#407', 'tengo 2 canales' => 'tengo 2 canales' }
      .each { |text, wanted| expect(DaliChannels::Choices.resolve(text, choices)).to eq(wanted) }
    expect(DaliChannels::Choices.resolve('1', [])).to eq('1')
  end
end
