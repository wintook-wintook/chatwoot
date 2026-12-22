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
    it 'traduce el error de Meta a palabras sencillas con qué hacer' do
      finding = described_class.translate(provider: 'whatsapp_cloud', error: '(#131047) Re-engagement message')

      expect(finding.to_h).to include('code' => 'message.whatsapp_cloud.131047', 'status' => 'fail',
                                      'title' => 'Pasaron más de 24 horas desde el último mensaje del cliente')
      expect(finding.action).to include('plantilla aprobada')
      expect(described_class.translate(provider: 'whatsapp_cloud', error: '190').code).to eq('message.whatsapp_cloud.190')
    end

    it 'lo que no conoce lo deja tal cual, sin esconderlo' do
      finding = described_class.translate(provider: 'whatsapp_cloud', error: '(#999999) Algo raro pasó')
      expect(finding.to_h).to include('code' => 'message.whatsapp_cloud.999999', 'detail' => '(#999999) Algo raro pasó')
      expect(described_class.translate(provider: 'sms', error: 'sin código').code).to eq('message.sms.unknown')
    end
  end
end
