require 'rails_helper'

# docs/agente_soporte_plan.md F0: la forma común de los hallazgos y el catálogo de errores.
RSpec.describe Support::Report do
  let(:fail_finding) do
    { code: 'channel.email.reauthorization_required', status: 'fail', title: 'El correo se desconectó', action: 'Reconectar' }
  end

  it 'toma el peor estado, enseña primero lo que falla y da los códigos de los problemas' do
    report = described_class.new(check: 'channel', target: 'Correo soporte',
                                 findings: [{ code: 'channel.email.last_inbound', status: 'ok', title: 'Último correo hoy' },
                                            fail_finding, { code: 'channel.email.errors', status: 'warn', title: '3 errores' }])

    expect(report.status).to eq('fail')
    expect(report.to_h['findings'].pluck('status')).to eq(%w[fail warn ok])
    expect(report.problem_codes).to eq(%w[channel.email.errors channel.email.reauthorization_required])
  end

  it 'no acepta revisiones, códigos ni estados inventados' do
    expect { described_class.new(check: 'magia', findings: []) }.to raise_error(ArgumentError, /revisión desconocida/)
    expect { Support::Finding.new(code: 'Correo Roto', status: 'fail', title: 'x') }.to raise_error(ArgumentError, /código/)
    expect { Support::Finding.new(code: 'a.b', status: 'grave', title: 'x') }.to raise_error(ArgumentError, /estado/)
    expect { Support::Finding.new(code: 'a.b', status: 'ok', title: 'x', color: 'rojo') }.to raise_error(ArgumentError, /desconocidos/)
  end

  describe Support::ErrorCatalog do
    it 'traduce el error de Meta, en sus dos formas, a palabras sencillas con qué hacer' do
      finding = described_class.translate(provider: 'whatsapp', error: '131047: Re-engagement message')
      expect(finding.to_h).to include('code' => 'message.whatsapp.131047', 'status' => 'fail',
                                      'title' => 'Pasaron más de 24 horas desde el último mensaje del cliente')
      expect(finding.action).to include('plantilla aprobada')

      body = '{"error":{"message":"Error validating access token","type":"OAuthException","code":190}}'
      expect(described_class.translate(provider: 'whatsapp', error: body).code).to eq('message.whatsapp.190')
    end

    it 'un código de Meta que no está en el catálogo usa el texto por grupo; lo desconocido sale tal cual' do
      template = described_class.translate(provider: 'whatsapp', error: '132015: Template is paused')
      expect(template).to have_attributes(code: 'message.whatsapp.132015', title: include('Problema con la plantilla'))

      other = described_class.translate(provider: 'whatsapp', error: 'Algo raro pasó')
      expect(other).to have_attributes(code: 'message.whatsapp.unknown', detail: 'Algo raro pasó')
      expect(described_class.translate(provider: 'sms', error: 'sin código').code).to eq('message.sms.unknown')
    end

    it 'Facebook, Instagram, Twilio y Telegram, por código o por el texto cuando el código no basta' do
      expect(described_class.translate(provider: 'facebook_page', error: '551 - This person isn\'t available right now.').code)
        .to eq('message.facebook_page.551')
      window = described_class.translate(provider: 'instagram', error: '10 - (#10) This message is sent outside of allowed window.')
      expect(window).to have_attributes(code: 'message.instagram.window_24h', action: include('vuelva a escribir'))
      expect(described_class.translate(provider: 'twilio', error: '21610 - Attempt to send to unsubscribed recipient').title)
        .to include('STOP')
      expect(described_class.translate(provider: 'telegram', error: '403, Forbidden: bot was blocked by the user').code)
        .to eq('message.telegram.bot_blocked')
      expect(described_class.translate(provider: 'telegram', error: '400, Bad Request: wrong file').code).to eq('message.telegram.400')
    end
  end
end
