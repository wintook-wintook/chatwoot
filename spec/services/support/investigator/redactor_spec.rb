require 'rails_helper'

RSpec.describe Support::Investigator::Redactor do
  it 'tapa correos, teléfonos, RFC y secretos, también dentro de un JSON guardado como texto' do
    raw = { 'nota' => 'Escríbele a rosa@example.com o al +52 81 1234 5678, RFC GOMR800101AB1',
            'accion' => '{"webhook":"https://hooks.example.com/T0/B1/abc?key=1","access_token":"abc123","params":["ana@example.com"]}',
            'error' => "Bearer abc.def-123 falló con sk-#{'a1' * 12}" }
    out = described_class.data(raw)
    expect(out['nota']).to eq('Escríbele a [correo] o al [número], RFC [rfc]')
    expect(out['accion']).to eq('webhook' => 'https://hooks.example.com/…', 'access_token' => '[oculto]', 'params' => ['[correo]'])
    expect(out['error']).to eq('Bearer [oculto] falló con [oculto]')
  end

  it 'tapa la contraseña que va dentro de una liga y las llaves con nombre de persona' do
    expect(described_class.data('postgres://ana:clave@db.example.com:5432/x')).to eq('postgres://db.example.com:5432/…')
    expect(described_class.data({ 'contact_name' => 'Rosa', 'imap_address' => 'imap.gmail.com' }))
      .to eq('contact_name' => '[oculto]', 'imap_address' => 'imap.gmail.com')
  end

  it 'deja lo que sirve para investigar: fechas, números y estados' do
    row = { 'id' => 1_234_567_890, 'cuando' => '2026-12-24 00:02:23', 'status' => 'failed', 'error' => 'Meta 132001',
            'at' => '{"at":"2026-12-24T00:02:23Z"}' }
    expect(described_class.data(row)).to eq(row.merge('at' => { 'at' => '2026-12-24T00:02:23Z' }))
  end

  it 'en el código solo tapa secretos' do
    expect(described_class.code("API_KEY = 'zxcvbnm12345'")).to eq("API_KEY = '[oculto]'")
    expect(described_class.code('version: 20261224170000 # soporte@example.com')).to eq('version: 20261224170000 # soporte@example.com')
  end
end
