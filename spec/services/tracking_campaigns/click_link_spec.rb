# frozen_string_literal: true

require 'rails_helper'

# Campaña con IA — ligas contadas en los correos: liga con texto (no la dirección larga), token corto y firmado, las
# imágenes y las ligas de la plataforma (baja) no se tocan, y los tokens de antes se siguen leyendo.
RSpec.describe TrackingCampaigns::ClickLink do
  let(:account) { create(:account) }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Webinar', engine: '2', status: 'running', scheduled_for: 1.day.ago,
                                       brief: { 'links' => [{ 'name' => 'Regístrate', 'url' => 'https://zoom.us/meeting/register/abc' },
                                                            { 'name' => 'Liga', 'url' => 'https://ejemplo.mx/folleto' }] })
  end
  let(:tracking) { create(:contact_tracking, account: account, tracking_campaign: campaign) }

  around { |example| with_modified_env(FRONTEND_URL: 'https://app.kontrolya.mx') { example.run } }

  def token_of(text) = text[%r{https://app\.kontrolya\.mx/c/([^)\s]+)}, 1]

  it 'una liga suelta sale como [texto](liga contada) con el nombre de la ficha y el punto afuera' do
    text = described_class.wrap('Entra aquí: https://zoom.us/meeting/register/abc.', tracking)
    expect(text).to match(%r{\AEntra aquí: \[Regístrate\]\(https://app\.kontrolya\.mx/c/[0-9a-z]+-\h{10}-L0\)\.\z})
    expect(described_class.read(token_of(text))).to eq([tracking.id, 'https://zoom.us/meeting/register/abc'])
  end

  it 'sin nombre (o «Liga»), el texto es el dominio y la ruta corta' do
    text = described_class.wrap('Ve https://www.otro.mx/eventos/2026/diciembre/registro?x=1 y https://ejemplo.mx/folleto', tracking)
    expect(text).to include('[otro.mx/eventos/2026/…](')
    expect(text).to include('[ejemplo.mx/folleto](')
    token = token_of(text)
    expect(token.length).to be < 120
    expect(described_class.read(token)).to eq([tracking.id, 'https://www.otro.mx/eventos/2026/diciembre/registro?x=1'])
  end

  it 'no toca imágenes ni las ligas de la plataforma (baja)' do
    body = "![Flyer](https://cdn.mx/flyer.png)\n\n[Darse de baja](https://app.kontrolya.mx/baja/1-abc)"
    expect(described_class.wrap(body, tracking)).to eq(body)
  end

  it 'una liga markdown se cuenta y conserva su texto' do
    text = described_class.wrap('[Ver más](https://ejemplo.mx/x)', tracking)
    expect(text).to start_with('[Ver más](https://app.kontrolya.mx/c/')
  end

  it 'un token alterado no vale; el de antes (MessageVerifier) sí' do
    token = token_of(described_class.wrap('https://ejemplo.mx/x', tracking))
    other = Base64.urlsafe_encode64('https://malo.mx', padding: false)
    expect(described_class.read(token.sub(/-[^-]+\z/, "-#{other}"))).to be_nil
    old = described_class.verifier.generate([tracking.id, 'https://ejemplo.mx/viejo'])
    expect(described_class.read(old)).to eq([tracking.id, 'https://ejemplo.mx/viejo'])
  end

  it 'el clic con el token corto se registra y redirige' do
    token = token_of(described_class.wrap('https://ejemplo.mx/x', tracking))
    expect(Rails.application.routes.recognize_path("/c/#{token}")).to include(token: token)
  end
end
