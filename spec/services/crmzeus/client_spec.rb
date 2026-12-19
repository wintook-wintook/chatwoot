require 'rails_helper'

RSpec.describe Crmzeus::Client do
  let(:base_url) { 'http://crmzeus.test:3000/' }
  let(:test_url) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/test' }
  let(:client) { described_class.new(base_url: base_url, token: 'tok') }

  describe '#test_connection' do
    it 'manda el token en el header y regresa el TITULO cuando ERROR es 0' do
      stub = stub_request(:post, test_url).with(headers: { 'api_access_token' => 'tok' })
                                          .to_return(status: 200, body: { ERROR: '0', TITULO: 'Conexión establecida' }.to_json)

      expect(client.test_connection).to eq('Conexión establecida')
      expect(stub).to have_been_requested
    end

    it 'levanta el TITULO cuando ERROR es 1 (versión mínima)' do
      stub_request(:post, test_url).to_return(status: 200, body: { ERROR: '1', TITULO: 'Actualice la BD' }.to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'Actualice la BD')
    end

    it 'levanta el mensaje de CRMZeus con token inválido ([{error, opc}])' do
      stub_request(:post, test_url).to_return(status: 404, body: [{ error: true, opc: 'El token proporcionado no es válido' }].to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'El token proporcionado no es válido')
    end

    it 'levanta el mensaje con el formato {error, message}' do
      stub_request(:post, test_url).to_return(status: 401, body: { error: 'unauthorized', message: 'Token vencido' }.to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'Token vencido')
    end

    it 'levanta el código cuando la respuesta no es JSON' do
      stub_request(:post, test_url).to_return(status: 500, body: 'TypeError: …')

      expect { client.test_connection }.to raise_error(described_class::Error, 'CRMZeus respondió 500')
    end

    it 'levanta un error legible si no responde' do
      stub_request(:post, test_url).to_timeout

      expect { client.test_connection }.to raise_error(described_class::Error, /no respondió a tiempo/)
    end

    it 'levanta un error legible si no hay conexión' do
      stub_request(:post, test_url).to_raise(Errno::ECONNREFUSED)

      expect { client.test_connection }.to raise_error(described_class::Error, /No se pudo conectar/)
    end
  end

  describe '#upsert_organization' do
    let(:upd_url) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v2/org/upd_Organizacion' }

    it 'manda el body a v2 y regresa la liga y la clave final' do
      response = { error: false, CLIENTE_ID: 373_461, CLAVE: 'WT199261', CLAVE_CLIENTE_ID: 373_462, DIR_CLI_ID: 373_463 }
      stub = stub_request(:post, upd_url).with(body: { 'TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Sol' }.to_json)
                                         .to_return(status: 200, body: response.to_json)

      expect(client.upsert_organization('TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Sol'))
        .to include('CLIENTE_ID' => 373_461, 'CLAVE' => 'WT199261', 'CLAVE_CLIENTE_ID' => 373_462, 'DIR_CLI_ID' => 373_463)
      expect(stub).to have_been_requested
    end

    it 'levanta el mensaje de validación (422 { error, message })' do
      body = { error: true, message: 'Ya está dado de alta otro cliente o prospecto con la misma Clave, favor de verificarlo' }
      stub_request(:post, upd_url).to_return(status: 422, body: body.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, /misma Clave/)
    end

    it '409 exists: levanta Exists con el CLIENTE_ID y el TIPO_ORG del que ya existía (2026-12-19)' do
      body = { error: true, code: 'exists', TIPO_ORG: 2, CLIENTE_ID: 373_500, message: 'Ya existe el prospecto 373500' }
      stub_request(:post, upd_url).to_return(status: 409, body: body.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Exists) { |error|
        expect(error).to have_attributes(crmzeus_id: 373_500, tipo_org: 2, message: 'Ya existe el prospecto 373500', prospect?: true)
      }
    end

    it '409 sin code exists es un error común' do
      stub_request(:post, upd_url).to_return(status: 409, body: { error: true, message: 'Otro conflicto' }.to_json)

      expect { client.upsert_organization({}) }.to raise_error(an_instance_of(described_class::Error), 'Otro conflicto')
    end

    it 'levanta el mensaje de token (401 { error, message })' do
      stub_request(:post, upd_url).to_return(status: 401, body: { error: true, message: 'El token proporcionado no es válido' }.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, 'El token proporcionado no es válido')
    end

    it 'muestra solo la primera línea de una traza' do
      stub_request(:post, upd_url).to_return(status: 500, body: "TypeError: x is undefined\n    at utils.js:10".to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, 'TypeError: x is undefined')
    end

    it 'levanta error si no regresa CLIENTE_ID' do
      stub_request(:post, upd_url).to_return(status: 200, body: { error: false }.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, /no regresó/)
    end
  end

  describe '#catalog' do
    it 'regresa los renglones del catálogo (v1) con sus filtros' do
      stub_request(:post, 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/catalog/getLst_Ciudad')
        .with(body: { ESTADO_ID: 19 }.to_json)
        .to_return(status: 200, body: [{ CIUDAD_ID: 900, NOMBRE: 'MONTERREY' }].to_json)

      expect(client.catalog('getLst_Ciudad', { ESTADO_ID: 19 })).to eq([{ 'CIUDAD_ID' => 900, 'NOMBRE' => 'MONTERREY' }])
    end
  end

  it 'rechaza URL sin http(s)' do
    expect { described_class.new(base_url: 'ftp://x', token: 't').test_connection }.to raise_error(described_class::Error, /http/)
  end

  it 'exige URL y token' do
    expect { described_class.new(base_url: '', token: 't') }.to raise_error(described_class::Error)
  end

  describe '.for_account' do
    let(:account) { create(:account) }

    it 'usa el hook crmzeus activo de la cuenta' do
      settings = { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok', webhook: 'http://x/webhook', webhook_id: 1 }
      create(:integrations_hook, account: account, app_id: 'crmzeus', settings: settings)
      stub_request(:post, test_url).to_return(status: 200, body: { ERROR: '0', TITULO: 'ok' }.to_json)

      expect(described_class.for_account(account).test_connection).to eq('ok')
    end

    it 'levanta error si no hay integración activa' do
      expect { described_class.for_account(account) }.to raise_error(described_class::Error, /no está activa/)
    end
  end
end
